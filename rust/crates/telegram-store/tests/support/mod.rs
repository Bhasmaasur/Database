//! A small Telegram server for tests: the real transport and encryption, with just the calls this
//! app makes, so the whole client can run without an account or a network.

use std::collections::{HashMap, HashSet};
use std::io::Read as _;
use std::sync::atomic::{AtomicI64, Ordering};
use std::sync::{Arc, Mutex, MutexGuard};
use std::time::{SystemTime, UNIX_EPOCH};

use grammers_crypto::AuthKey;
use grammers_crypto::aes::{ige_decrypt, ige_encrypt};
use grammers_tl_types as tl;
use grammers_tl_types::{Cursor, Deserializable, Identifiable, Serializable};
use sha2::{Digest as _, Sha256};
use tokio::io::{AsyncReadExt as _, AsyncWriteExt as _};
use tokio::net::{TcpListener, TcpStream};

pub const HOME_DC: i32 = 2;
pub const FILE_DC: i32 = 4;
pub const API_ID: i32 = 12345;
pub const API_HASH: &str = "0123456789abcdef0123456789abcdef";
pub const PHONE: &str = "+15555550100";
pub const CODE: &str = "24680";

const PRIME: &str = "c71caeb9c6b1c9048e6c522f70f13f73980d40238e3e21c14934d037563d930f48198a0aa7c14058229493d22530f4dbfa336f6e0ac925139543aed44cce7c3720fd51f69458705ac68cd4fe6b6b13abdc9746512969328454f18faf8c595f642477fe96bb2a941d5bcd1d4ac8cc49880708fa9b378e3c4f3a9060bee67cf9a4a4a695811051907e162753b56b0f6b410dba74d8a84b2a14b3144e0ef1284754fd17ed950d5965b4b9dd46582db1178d169c6bc465b0d6ff9ca3928fef5b9ae4e418fc15e83ebea0f87fa9ff5eed70050ded2849f47bf959d956850ce929851f0d8115f635b105ee2e4e15d04b2454bf6f4fadf034b10403119cd8e3b92fcc5b";

pub struct StoredMessage {
    pub id: i32,
    pub name: String,
    pub caption: String,
    pub bytes: Vec<u8>,
    pub is_document: bool,
}

#[derive(Default)]
pub struct State {
    pub messages: Vec<StoredMessage>,
    pub next_id: i32,
    parts: HashMap<i64, HashMap<i32, Vec<u8>>>,
    seen_random: HashSet<i64>,
    pub signed_in: bool,
    pub needs_password: bool,
    pub wrong_passwords_left: u32,
    /// Files live in another data centre, which needs its own sign-in.
    pub files_elsewhere: bool,
    file_dc_signed_in: bool,
    /// Answers to give, in order, before really handling a call: (call, error code, message).
    pub errors: Vec<(u32, i32, String)>,
    /// Handles the next matching call but closes the connection instead of answering.
    pub drop_answer_to: Option<u32>,
    pub reference: u8,
    pub calls: Vec<u32>,
}

impl State {
    pub fn count(&self, call: u32) -> usize {
        self.calls.iter().filter(|seen| **seen == call).count()
    }

    pub fn add_document(&mut self, name: &str, bytes: Vec<u8>) -> i32 {
        self.add(name, "", bytes, true)
    }

    pub fn add_text(&mut self, text: &str) -> i32 {
        self.add("", text, Vec::new(), false)
    }

    fn add(&mut self, name: &str, caption: &str, bytes: Vec<u8>, is_document: bool) -> i32 {
        // Real IDs are shared by all private chats, so they have gaps.
        self.next_id += 3;
        self.messages.push(StoredMessage {
            id: self.next_id,
            name: name.to_string(),
            caption: caption.to_string(),
            bytes,
            is_document,
        });
        self.next_id
    }
}

#[derive(Clone)]
pub struct Server {
    pub state: Arc<Mutex<State>>,
    pub home_port: u16,
    pub file_port: u16,
    hang_up: Arc<tokio::sync::Notify>,
}

pub fn auth_key(dc: i32) -> [u8; 256] {
    std::array::from_fn(|i| (i as u8).wrapping_mul(31).wrapping_add(dc as u8))
}

impl Server {
    pub async fn start(host: &str, home_port: u16, file_port: u16) -> Self {
        let home = TcpListener::bind((host, home_port)).await.unwrap();
        let file = TcpListener::bind((host, file_port)).await.unwrap();
        let server = Self {
            state: Arc::new(Mutex::new(State::default())),
            home_port: home.local_addr().unwrap().port(),
            file_port: file.local_addr().unwrap().port(),
            hang_up: Arc::default(),
        };
        for (listener, dc) in [(home, HOME_DC), (file, FILE_DC)] {
            let server = server.clone();
            tokio::spawn(async move {
                while let Ok((stream, _)) = listener.accept().await {
                    let server = server.clone();
                    tokio::spawn(async move {
                        tokio::select! {
                            () = server.serve(stream, dc) => {}
                            () = server.hang_up.notified() => {}
                        }
                    });
                }
            });
        }
        server
    }

    pub fn state(&self) -> MutexGuard<'_, State> {
        self.state.lock().unwrap()
    }

    /// Closes all connections, as happens while a phone sleeps.
    pub fn hang_up(&self) {
        self.hang_up.notify_waiters();
    }

    /// A saved session that points at this server and already shares keys with it.
    pub fn session(&self, host: &str) -> String {
        use base64::Engine as _;
        let dc = |id: i32, port: u16| {
            serde_json::json!({
                "id": id,
                "v4": format!("{host}:{port}"),
                "v6": format!("[::ffff:{host}]:{port}"),
                "key": base64::engine::general_purpose::STANDARD.encode(auth_key(id)),
            })
        };
        serde_json::json!({
            "v": 1,
            "home": HOME_DC,
            "dcs": [dc(HOME_DC, self.home_port), dc(FILE_DC, self.file_port)],
        })
        .to_string()
    }

    async fn serve(&self, mut stream: TcpStream, dc: i32) {
        stream.set_nodelay(true).unwrap();
        let mut connection = Connection {
            key: AuthKey::from_bytes(auth_key(dc)),
            session: [0; 8],
            sent: 0,
        };
        loop {
            let mut length = [0; 4];
            if stream.read_exact(&mut length).await.is_err() {
                return;
            }
            let mut frame = vec![0; i32::from_le_bytes(length) as usize - 4];
            if stream.read_exact(&mut frame).await.is_err() {
                return;
            }
            let payload = &frame[4..frame.len() - 4];
            for (id, body) in connection.open(payload) {
                match self.answer(dc, &body) {
                    Answer::None => {}
                    Answer::Drop => return,
                    Answer::Result(result) => {
                        let mut reply = 0xf35c_6d01_u32.to_bytes();
                        id.append_to(&mut reply);
                        reply.extend(result);
                        if stream.write_all(&connection.seal(&reply)).await.is_err() {
                            return;
                        }
                    }
                }
            }
        }
    }

    fn answer(&self, dc: i32, body: &[u8]) -> Answer {
        let mut call = u32::from_bytes(body).unwrap();
        let mut body = body[4..].to_vec();
        if call == 0x3072_cfa1 {
            let packed = Vec::<u8>::from_bytes(&body).unwrap();
            let mut plain = Vec::new();
            flate2::read::GzDecoder::new(&packed[..])
                .read_to_end(&mut plain)
                .unwrap();
            call = u32::from_bytes(&plain).unwrap();
            body = plain[4..].to_vec();
        }
        // Acknowledgements, requests for salts and signs of life need no answer.
        if call == tl::types::MsgsAck::CONSTRUCTOR_ID
            || call == tl::functions::PingDelayDisconnect::CONSTRUCTOR_ID
            || call == tl::functions::GetFutureSalts::CONSTRUCTOR_ID
        {
            return Answer::None;
        }
        let mut state = self.state();
        state.calls.push(call);
        if let Some(index) = state.errors.iter().position(|(on, ..)| *on == call) {
            let (_, code, message) = state.errors.remove(index);
            return error(code, &message);
        }
        let drop_answer = state.drop_answer_to == Some(call);
        let answer = handle(&mut state, dc, call, &body, self);
        if drop_answer {
            state.drop_answer_to = None;
            return Answer::Drop;
        }
        answer
    }
}

enum Answer {
    None,
    Drop,
    Result(Vec<u8>),
}

fn error(code: i32, message: &str) -> Answer {
    let mut bytes = tl::types::RpcError::CONSTRUCTOR_ID.to_bytes();
    tl::types::RpcError {
        error_code: code,
        error_message: message.to_string(),
    }
    .append_to(&mut bytes);
    Answer::Result(bytes)
}

fn reply<T: Serializable>(value: &T) -> Answer {
    Answer::Result(value.to_bytes())
}

fn parse<T: Deserializable>(body: &[u8]) -> T {
    T::deserialize(&mut Cursor::from_slice(body)).unwrap()
}

fn handle(state: &mut State, dc: i32, call: u32, body: &[u8], server: &Server) -> Answer {
    use tl::functions as f;

    if call == f::InvokeWithLayer::<f::help::GetConfig>::CONSTRUCTOR_ID {
        // layer:int, then initConnection#c1cd5ea9 flags:# api_id:int ...
        let api_id = i32::from_bytes(&body[12..16]).unwrap();
        if api_id != API_ID {
            return error(400, "API_ID_INVALID");
        }
        return reply(&config(dc, server));
    }

    let open_calls = [
        f::auth::SendCode::CONSTRUCTOR_ID,
        f::auth::ResendCode::CONSTRUCTOR_ID,
        f::auth::SignIn::CONSTRUCTOR_ID,
        f::auth::CheckPassword::CONSTRUCTOR_ID,
        f::account::GetPassword::CONSTRUCTOR_ID,
        f::auth::ImportAuthorization::CONSTRUCTOR_ID,
    ];
    let authorized = if dc == HOME_DC {
        state.signed_in
    } else {
        state.file_dc_signed_in
    };
    if !authorized && !open_calls.contains(&call) {
        return error(401, "AUTH_KEY_UNREGISTERED");
    }

    match call {
        f::auth::SendCode::CONSTRUCTOR_ID => {
            let request: f::auth::SendCode = parse(body);
            if request.api_id != API_ID || request.api_hash != API_HASH {
                return error(400, "API_ID_INVALID");
            }
            if request.phone_number != PHONE {
                return error(400, "PHONE_NUMBER_INVALID");
            }
            reply(&sent_code(
                tl::types::auth::SentCodeTypeApp { length: 5 }.into(),
                true,
            ))
        }
        f::auth::ResendCode::CONSTRUCTOR_ID => {
            let request: f::auth::ResendCode = parse(body);
            assert_eq!(request.phone_code_hash, "hash");
            reply(&sent_code(
                tl::types::auth::SentCodeTypeSms { length: 5 }.into(),
                false,
            ))
        }
        f::auth::SignIn::CONSTRUCTOR_ID => {
            let request: f::auth::SignIn = parse(body);
            assert_eq!(request.phone_code_hash, "hash");
            if request.phone_code.as_deref() != Some(CODE) {
                return error(400, "PHONE_CODE_INVALID");
            }
            if state.needs_password {
                return error(401, "SESSION_PASSWORD_NEEDED");
            }
            state.signed_in = true;
            reply(&authorization())
        }
        f::account::GetPassword::CONSTRUCTOR_ID => reply(&password()),
        f::auth::CheckPassword::CONSTRUCTOR_ID => {
            if state.wrong_passwords_left > 0 {
                state.wrong_passwords_left -= 1;
                return error(400, "PASSWORD_HASH_INVALID");
            }
            state.signed_in = true;
            reply(&authorization())
        }
        f::auth::LogOut::CONSTRUCTOR_ID => {
            state.signed_in = false;
            reply(&tl::enums::auth::LoggedOut::Out(tl::types::auth::LoggedOut {
                future_auth_token: None,
            }))
        }
        f::auth::ExportAuthorization::CONSTRUCTOR_ID => {
            let request: f::auth::ExportAuthorization = parse(body);
            assert_eq!(request.dc_id, FILE_DC);
            reply(&tl::enums::auth::ExportedAuthorization::Authorization(
                tl::types::auth::ExportedAuthorization {
                    id: 77,
                    bytes: vec![1, 2, 3],
                },
            ))
        }
        f::auth::ImportAuthorization::CONSTRUCTOR_ID => {
            let request: f::auth::ImportAuthorization = parse(body);
            assert_eq!((dc, request.id), (FILE_DC, 77));
            state.file_dc_signed_in = true;
            reply(&authorization())
        }
        f::updates::GetState::CONSTRUCTOR_ID => {
            reply(&tl::enums::updates::State::State(tl::types::updates::State {
                pts: 1,
                qts: 1,
                date: now() as i32,
                seq: 1,
                unread_count: 0,
            }))
        }
        f::users::GetUsers::CONSTRUCTOR_ID => reply(&vec![user()]),
        f::upload::SaveFilePart::CONSTRUCTOR_ID => {
            let request: f::upload::SaveFilePart = parse(body);
            state
                .parts
                .entry(request.file_id)
                .or_default()
                .insert(request.file_part, request.bytes);
            reply(&true)
        }
        f::upload::SaveBigFilePart::CONSTRUCTOR_ID => {
            let request: f::upload::SaveBigFilePart = parse(body);
            state
                .parts
                .entry(request.file_id)
                .or_default()
                .insert(request.file_part, request.bytes);
            reply(&true)
        }
        f::messages::SendMedia::CONSTRUCTOR_ID => {
            let request: f::messages::SendMedia = parse(body);
            assert_eq!(request.peer, tl::enums::InputPeer::PeerSelf);
            if !state.seen_random.insert(request.random_id) {
                return error(500, "RANDOM_ID_DUPLICATE");
            }
            let tl::enums::InputMedia::UploadedDocument(media) = request.media else {
                return error(400, "MEDIA_INVALID");
            };
            let (file_id, count, name) = match media.file {
                tl::enums::InputFile::File(file) => (file.id, file.parts, file.name),
                tl::enums::InputFile::Big(file) => (file.id, file.parts, file.name),
                _ => return error(400, "MEDIA_INVALID"),
            };
            let mut parts = state.parts.remove(&file_id).unwrap_or_default();
            let mut bytes = Vec::new();
            for part in 0..count {
                match parts.remove(&part) {
                    Some(part) => bytes.extend(part),
                    None => return error(400, "FILE_PARTS_INVALID"),
                }
            }
            let id = state.add(&name, &request.message, bytes, true);
            reply(&tl::enums::Updates::Updates(tl::types::Updates {
                updates: vec![
                    tl::types::UpdateMessageId {
                        id,
                        random_id: request.random_id,
                    }
                    .into(),
                ],
                users: vec![],
                chats: vec![],
                date: now() as i32,
                seq: 0,
            }))
        }
        f::messages::Search::CONSTRUCTOR_ID => {
            let request: f::messages::Search = parse(body);
            let page = page(
                state,
                request.offset_id,
                request.min_id,
                request.limit,
                true,
            );
            reply(&page)
        }
        f::messages::GetHistory::CONSTRUCTOR_ID => {
            let request: f::messages::GetHistory = parse(body);
            let page = page(
                state,
                request.offset_id,
                request.min_id,
                request.limit,
                false,
            );
            reply(&page)
        }
        f::messages::GetMessages::CONSTRUCTOR_ID => {
            let request: f::messages::GetMessages = parse(body);
            let messages = request
                .id
                .iter()
                .map(|id| {
                    let tl::enums::InputMessage::Id(id) = id else {
                        panic!("unexpected message reference")
                    };
                    state
                        .messages
                        .iter()
                        .find(|message| message.id == id.id)
                        .map_or_else(
                            || {
                                tl::enums::Message::Empty(tl::types::MessageEmpty {
                                    id: id.id,
                                    peer_id: None,
                                })
                            },
                            |message| to_message(state, message),
                        )
                })
                .collect();
            reply(&messages_reply(messages))
        }
        f::messages::DeleteMessages::CONSTRUCTOR_ID => {
            let request: f::messages::DeleteMessages = parse(body);
            state
                .messages
                .retain(|message| !request.id.contains(&message.id));
            reply(&tl::enums::messages::AffectedMessages::Messages(
                tl::types::messages::AffectedMessages {
                    pts: 1,
                    pts_count: 1,
                },
            ))
        }
        f::upload::GetFile::CONSTRUCTOR_ID => {
            let request: f::upload::GetFile = parse(body);
            let tl::enums::InputFileLocation::InputDocumentFileLocation(location) =
                request.location
            else {
                return error(400, "LOCATION_INVALID");
            };
            if location.file_reference != [state.reference] {
                return error(400, "FILE_REFERENCE_EXPIRED");
            }
            assert_eq!(request.offset % i64::from(request.limit), 0);
            assert_eq!(request.limit % 4096, 0);
            assert_eq!(1024 * 1024 % request.limit, 0);
            let message = state
                .messages
                .iter()
                .find(|message| i64::from(message.id) == location.id)
                .unwrap();
            let start = (request.offset as usize).min(message.bytes.len());
            let end = (start + request.limit as usize).min(message.bytes.len());
            reply(&tl::enums::upload::File::File(tl::types::upload::File {
                r#type: tl::enums::storage::FileType::FilePartial,
                mtime: 0,
                bytes: message.bytes[start..end].to_vec(),
            }))
        }
        call => panic!("unexpected call {}", tl::name_for_id(call)),
    }
}

fn page(
    state: &State,
    before: i32,
    after: i32,
    limit: i32,
    documents_only: bool,
) -> tl::enums::messages::Messages {
    let messages = state
        .messages
        .iter()
        .rev()
        .filter(|message| message.is_document || !documents_only)
        .filter(|message| (before == 0 || message.id < before) && message.id > after)
        .take(limit as usize)
        .map(|message| to_message(state, message))
        .collect();
    messages_reply(messages)
}

fn messages_reply(messages: Vec<tl::enums::Message>) -> tl::enums::messages::Messages {
    tl::enums::messages::Messages::Messages(tl::types::messages::Messages {
        messages,
        topics: vec![],
        chats: vec![],
        users: vec![],
    })
}

fn to_message(state: &State, stored: &StoredMessage) -> tl::enums::Message {
    let media = stored.is_document.then(|| {
        let document = tl::types::Document {
            id: i64::from(stored.id),
            access_hash: 5,
            file_reference: vec![state.reference],
            date: now() as i32,
            mime_type: "application/octet-stream".into(),
            size: stored.bytes.len() as i64,
            thumbs: None,
            video_thumbs: None,
            dc_id: if state.files_elsewhere {
                FILE_DC
            } else {
                HOME_DC
            },
            attributes: vec![
                tl::types::DocumentAttributeFilename {
                    file_name: stored.name.clone(),
                }
                .into(),
            ],
        };
        tl::types::MessageMediaDocument {
            nopremium: false,
            spoiler: false,
            video: false,
            round: false,
            voice: false,
            document: Some(document.into()),
            alt_documents: None,
            video_cover: None,
            video_timestamp: None,
            ttl_seconds: None,
        }
        .into()
    });
    tl::types::Message {
        out: true,
        mentioned: false,
        media_unread: false,
        silent: false,
        post: false,
        from_scheduled: false,
        legacy: false,
        edit_hide: false,
        pinned: false,
        noforwards: false,
        invert_media: false,
        offline: false,
        video_processing_pending: false,
        paid_suggested_post_stars: false,
        paid_suggested_post_ton: false,
        id: stored.id,
        from_id: None,
        from_boosts_applied: None,
        from_rank: None,
        peer_id: tl::types::PeerUser { user_id: 42 }.into(),
        saved_peer_id: None,
        fwd_from: None,
        via_bot_id: None,
        via_business_bot_id: None,
        guestchat_via_from: None,
        reply_to: None,
        date: now() as i32,
        message: stored.caption.clone(),
        media,
        reply_markup: None,
        entities: None,
        views: None,
        forwards: None,
        replies: None,
        edit_date: None,
        post_author: None,
        grouped_id: None,
        reactions: None,
        restriction_reason: None,
        ttl_period: None,
        quick_reply_shortcut_id: None,
        effect: None,
        factcheck: None,
        report_delivery_until_date: None,
        paid_message_stars: None,
        suggested_post: None,
        schedule_repeat_period: None,
        summary_from_language: None,
        rich_message: None,
    }
    .into()
}

fn sent_code(r#type: tl::enums::auth::SentCodeType, more: bool) -> tl::enums::auth::SentCode {
    tl::types::auth::SentCode {
        r#type,
        phone_code_hash: "hash".into(),
        next_type: more.then_some(tl::enums::auth::CodeType::Sms),
        timeout: None,
    }
    .into()
}

fn authorization() -> tl::enums::auth::Authorization {
    tl::enums::auth::Authorization::Authorization(tl::types::auth::Authorization {
        setup_password_required: false,
        otherwise_relogin_days: None,
        tmp_sessions: None,
        future_auth_token: None,
        user: user(),
    })
}

fn password() -> tl::enums::account::Password {
    let prime: Vec<u8> = (0..PRIME.len())
        .step_by(2)
        .map(|i| u8::from_str_radix(&PRIME[i..i + 2], 16).unwrap())
        .collect();
    let mut public = vec![0x35; 256];
    public[0] = 1;
    tl::types::account::Password {
        has_recovery: false,
        has_secure_values: false,
        has_password: true,
        current_algo: Some(
            tl::types::PasswordKdfAlgoSha256Sha256Pbkdf2Hmacsha512iter100000Sha256ModPow {
                salt1: vec![1; 40],
                salt2: vec![2; 16],
                g: 3,
                p: prime,
            }
            .into(),
        ),
        srp_b: Some(public),
        srp_id: Some(9),
        hint: Some("the usual".into()),
        email_unconfirmed_pattern: None,
        new_algo: tl::enums::PasswordKdfAlgo::Unknown,
        new_secure_algo: tl::enums::SecurePasswordKdfAlgo::Unknown,
        secure_random: vec![7; 256],
        pending_reset_date: None,
        login_email_pattern: None,
    }
    .into()
}

fn user() -> tl::enums::User {
    // Built from its wire form because the type has some fifty fields.
    let mut bytes = tl::types::User::CONSTRUCTOR_ID.to_bytes();
    // flags: access_hash, first_name, last_name, phone, self, premium
    (1_u32 | 1 << 1 | 1 << 2 | 1 << 4 | 1 << 10 | 1 << 28).append_to(&mut bytes);
    0_u32.append_to(&mut bytes);
    42_i64.append_to(&mut bytes);
    99_i64.append_to(&mut bytes);
    "Test".to_string().append_to(&mut bytes);
    "Person".to_string().append_to(&mut bytes);
    "15555550100".to_string().append_to(&mut bytes);
    tl::enums::User::from_bytes(&bytes).unwrap()
}

fn config(dc: i32, _server: &Server) -> tl::enums::Config {
    tl::types::Config {
        default_p2p_contacts: false,
        preload_featured_stickers: false,
        revoke_pm_inbox: false,
        blocked_mode: false,
        force_try_ipv6: false,
        date: now() as i32,
        expires: now() as i32 + 3600,
        test_mode: true,
        this_dc: dc,
        dc_options: vec![],
        dc_txt_domain_name: String::new(),
        chat_size_max: 0,
        megagroup_size_max: 0,
        forwarded_count_max: 0,
        online_update_period_ms: 0,
        offline_blur_timeout_ms: 0,
        offline_idle_timeout_ms: 0,
        online_cloud_timeout_ms: 0,
        notify_cloud_delay_ms: 0,
        notify_default_delay_ms: 0,
        push_chat_period_ms: 0,
        push_chat_limit: 0,
        edit_time_limit: 0,
        revoke_time_limit: 0,
        revoke_pm_time_limit: 0,
        rating_e_decay: 0,
        stickers_recent_limit: 0,
        channels_read_media_period: 0,
        tmp_sessions: None,
        call_receive_timeout_ms: 0,
        call_ring_timeout_ms: 0,
        call_connect_timeout_ms: 0,
        call_packet_timeout_ms: 0,
        me_url_prefix: String::new(),
        autoupdate_url_prefix: None,
        gif_search_username: None,
        venue_search_username: None,
        img_search_username: None,
        static_maps_provider: None,
        caption_length_max: 0,
        message_length_max: 0,
        webfile_dc_id: 0,
        suggested_lang_code: None,
        lang_pack_version: None,
        base_lang_pack_version: None,
        reactions_default: None,
        autologin_token: None,
    }
    .into()
}

trait AppendTo {
    fn append_to(&self, bytes: &mut Vec<u8>);
}

impl<T: Serializable> AppendTo for T {
    fn append_to(&self, bytes: &mut Vec<u8>) {
        bytes.extend(self.to_bytes());
    }
}

struct Connection {
    key: AuthKey,
    session: [u8; 8],
    sent: i32,
}

impl Connection {
    /// Returns the calls in one encrypted message.
    fn open(&mut self, payload: &[u8]) -> Vec<(i64, Vec<u8>)> {
        assert_eq!(payload[..8], self.key.key_id());
        let message_key: [u8; 16] = payload[8..24].try_into().unwrap();
        let (key, iv) = derive(&self.key.to_bytes(), &message_key, 0);
        let mut plain = payload[24..].to_vec();
        ige_decrypt(&mut plain, &key, &iv);
        let expected = sha(&[&self.key.to_bytes()[88..120], &plain]);
        assert_eq!(message_key, expected[8..24]);

        self.session = plain[8..16].try_into().unwrap();
        let id = i64::from_bytes(&plain[16..24]).unwrap();
        let length = i32::from_bytes(&plain[28..32]).unwrap() as usize;
        let body = &plain[32..32 + length];
        if u32::from_bytes(body).unwrap() != 0x73f1_f8dc {
            return vec![(id, body.to_vec())];
        }
        let count = i32::from_bytes(&body[4..8]).unwrap();
        let mut calls = Vec::new();
        let mut at = 8;
        for _ in 0..count {
            let id = i64::from_bytes(&body[at..at + 8]).unwrap();
            let length = i32::from_bytes(&body[at + 12..at + 16]).unwrap() as usize;
            calls.push((id, body[at + 16..at + 16 + length].to_vec()));
            at += 16 + length;
        }
        calls
    }

    fn seal(&mut self, body: &[u8]) -> Vec<u8> {
        static LAST: AtomicI64 = AtomicI64::new(0);
        let time = SystemTime::now().duration_since(UNIX_EPOCH).unwrap();
        let id = ((time.as_secs() as i64) << 32) | (i64::from(time.subsec_nanos()) << 2);
        let id = LAST
            .try_update(Ordering::SeqCst, Ordering::SeqCst, |last| {
                Some(id.max(last + 4) & !3)
            })
            .map(|last| id.max(last + 4) & !3)
            .unwrap()
            | 1;

        let mut plain = 0_i64.to_bytes();
        plain.extend(self.session);
        id.append_to(&mut plain);
        (self.sent * 2 + 1).append_to(&mut plain);
        (body.len() as i32).append_to(&mut plain);
        plain.extend(body);
        plain.resize((plain.len() + 12).next_multiple_of(16), 0);

        let auth = self.key.to_bytes();
        let message_key: [u8; 16] = sha(&[&auth[96..128], &plain])[8..24].try_into().unwrap();
        let (key, iv) = derive(&auth, &message_key, 8);
        ige_encrypt(&mut plain, &key, &iv);

        let mut frame = ((8 + 24 + plain.len() + 4) as i32).to_bytes();
        self.sent.append_to(&mut frame);
        frame.extend(self.key.key_id());
        frame.extend(message_key);
        frame.extend(plain);
        crc32fast::hash(&frame).append_to(&mut frame);
        self.sent += 1;
        frame
    }
}

fn sha(parts: &[&[u8]]) -> [u8; 32] {
    let mut hasher = Sha256::new();
    for part in parts {
        hasher.update(part);
    }
    hasher.finalize().into()
}

fn derive(auth: &[u8; 256], message_key: &[u8; 16], x: usize) -> ([u8; 32], [u8; 32]) {
    let a = sha(&[message_key, &auth[x..x + 36]]);
    let b = sha(&[&auth[40 + x..76 + x], message_key]);
    let join = |first: &[u8; 32], second: &[u8; 32]| {
        let mut joined = [0; 32];
        joined[..8].copy_from_slice(&first[..8]);
        joined[8..24].copy_from_slice(&second[8..24]);
        joined[24..].copy_from_slice(&first[24..]);
        joined
    };
    (join(&a, &b), join(&b, &a))
}

fn now() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap()
        .as_secs()
}
