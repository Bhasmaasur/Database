use std::io::SeekFrom;
use std::path::Path;
use std::sync::Arc;
use std::time::Duration;

use futures_util::stream::{self, StreamExt as _, TryStreamExt as _};
use grammers_client::{Client, SignInError, client::PasswordToken};
use grammers_mtsender::{ConnectionParams, InvocationError, SenderPool};
use grammers_session::{Session as _, storages::MemorySession};
use grammers_tl_types as tl;
use tokio::io::{AsyncReadExt as _, AsyncSeekExt as _, AsyncWriteExt as _};
use tokio::sync::Mutex;
use tokio::time::{sleep, timeout};

use crate::error::Error;
use crate::transfer::{Transfer, register};
use crate::session;

/// Telegram's largest part, and the size every part but the last must have.
const PART_SIZE: u64 = 512 * 1024;
/// Telegram wants the "big file" upload above this size.
const BIG_FILE: u64 = 10 * 1024 * 1024;
const PARALLEL_PARTS: usize = 4;
const PART_ATTEMPTS: u32 = 5;
const CONNECTION_ATTEMPTS: u32 = 3;
const SEARCH_PAGE: i32 = 100;
/// Covers connecting, one request and one flood wait.
const REQUEST_TIMEOUT: Duration = Duration::from_secs(100);
const RECONNECT_DELAY: Duration = Duration::from_millis(500);

pub struct SentCode {
    /// Whether the code went to the user's other Telegram apps rather than to SMS.
    pub in_app: bool,
    pub by_email: Option<String>,
    pub length: Option<u32>,
    pub can_resend: bool,
}

pub enum SignIn {
    Done,
    PasswordNeeded { hint: Option<String> },
}

pub struct Account {
    pub id: i64,
    pub name: String,
    pub phone: Option<String>,
    pub username: Option<String>,
    pub premium: bool,
}

pub struct Document {
    pub message_id: i32,
    pub name: String,
    pub size: i64,
    pub date: i32,
}

struct PendingSignIn {
    phone: String,
    code_hash: String,
    password: Option<tl::types::account::Password>,
}

pub struct Telegram {
    api_id: i32,
    api_hash: String,
    session: Arc<MemorySession>,
    client: Client,
    pending: Mutex<Option<PendingSignIn>>,
    copied_auth: Mutex<Vec<i32>>,
}

impl Drop for Telegram {
    fn drop(&mut self) {
        self.client.disconnect();
    }
}

impl Telegram {
    /// Must be called inside a Tokio runtime, which then drives the connection. Connects on the
    /// first request.
    pub fn open(
        api_id: i32,
        api_hash: String,
        session: Option<&str>,
        device: String,
        app_version: String,
    ) -> Result<Self, Error> {
        let session = Arc::new(session::load(session)?);
        let params = ConnectionParams {
            device_model: device,
            system_version: "Android".to_string(),
            app_version,
            ..ConnectionParams::default()
        };
        let SenderPool {
            runner,
            handle,
            updates,
        } = SenderPool::with_configuration(Arc::clone(&session), api_id, params);
        // This app never reads other chats, so incoming updates are dropped unread.
        drop(updates);
        tokio::spawn(runner.run());
        Ok(Self {
            api_id,
            api_hash,
            session,
            client: Client::new(handle),
            pending: Mutex::new(None),
            copied_auth: Mutex::new(Vec::new()),
        })
    }

    /// Holds the account's keys: only for the phone's secure storage.
    pub fn export_session(&self) -> Result<String, Error> {
        session::save(&self.session)
    }

    async fn invoke<R: tl::RemoteCall>(&self, request: &R) -> Result<R::Return, Error> {
        self.call(None, request).await.map_err(Error::from)
    }

    /// While a phone sleeps or changes networks its connection dies, which only the next request
    /// notices. That request then has to be sent again over a new connection.
    async fn call<R: tl::RemoteCall>(
        &self,
        dc: Option<i32>,
        request: &R,
    ) -> Result<R::Return, InvocationError> {
        let mut attempt = 1;
        loop {
            match self.call_once(dc, request).await {
                Err(error) if attempt < CONNECTION_ATTEMPTS && is_connection_lost(&error) => {
                    log::info!("Connecting to Telegram again: {error}");
                    sleep(RECONNECT_DELAY * attempt).await;
                    attempt += 1;
                }
                result => return result,
            }
        }
    }

    async fn call_once<R: tl::RemoteCall>(
        &self,
        dc: Option<i32>,
        request: &R,
    ) -> Result<R::Return, InvocationError> {
        let response = async {
            match dc {
                Some(dc) => self.client.invoke_in_dc(dc, request).await,
                None => self.client.invoke(request).await,
            }
        };
        timeout(REQUEST_TIMEOUT, response).await.unwrap_or_else(|_| {
            Err(InvocationError::Io(std::io::Error::new(
                std::io::ErrorKind::TimedOut,
                "no answer from Telegram",
            )))
        })
    }

    // Signing in

    pub async fn is_signed_in(&self) -> Result<bool, Error> {
        match self.invoke(&tl::functions::updates::GetState {}).await {
            Ok(_) => Ok(true),
            Err(Error::SessionInvalid) => Ok(false),
            Err(error) => Err(error),
        }
    }

    pub async fn send_code(&self, phone: &str) -> Result<SentCode, Error> {
        let request = tl::functions::auth::SendCode {
            phone_number: phone.to_string(),
            api_id: self.api_id,
            api_hash: self.api_hash.clone(),
            settings: tl::types::CodeSettings {
                allow_flashcall: false,
                current_number: false,
                allow_app_hash: false,
                allow_missed_call: false,
                allow_firebase: false,
                unknown_number: false,
                logout_tokens: None,
                token: None,
                app_sandbox: None,
            }
            .into(),
        };
        let sent = match self.call(None, &request).await {
            // The account lives in another data centre: PHONE_MIGRATE_X and similar.
            Err(InvocationError::Rpc(rpc)) if rpc.code == 303 => {
                self.move_home(rpc.value).await?;
                self.invoke(&request).await?
            }
            result => result?,
        };
        self.keep_sent_code(phone, sent).await
    }

    pub async fn resend_code(&self) -> Result<SentCode, Error> {
        let (phone, code_hash) = self.pending_code().await?;
        let sent = self
            .invoke(&tl::functions::auth::ResendCode {
                phone_number: phone.clone(),
                phone_code_hash: code_hash,
                reason: None,
            })
            .await?;
        self.keep_sent_code(&phone, sent).await
    }

    async fn move_home(&self, dc: Option<u32>) -> Result<(), Error> {
        let dc = dc
            .and_then(|dc| i32::try_from(dc).ok())
            .ok_or_else(|| Error::Telegram("unknown data centre".into()))?;
        self.session
            .set_home_dc_id(dc)
            .await
            .map_err(|_| Error::SessionInvalid)
    }

    async fn pending_code(&self) -> Result<(String, String), Error> {
        self.pending
            .lock()
            .await
            .as_ref()
            .map(|pending| (pending.phone.clone(), pending.code_hash.clone()))
            .ok_or(Error::SignInNotStarted)
    }

    async fn keep_sent_code(
        &self,
        phone: &str,
        sent: tl::enums::auth::SentCode,
    ) -> Result<SentCode, Error> {
        use tl::enums::auth::SentCodeType as Type;

        let tl::enums::auth::SentCode::Code(sent) = sent else {
            return Err(Error::Telegram(
                "this number cannot be signed in from here".into(),
            ));
        };
        let length = |length: i32| u32::try_from(length).ok().filter(|length| *length > 0);
        let (in_app, by_email, length) = match &sent.r#type {
            Type::App(code) => (true, None, length(code.length)),
            Type::Sms(code) => (false, None, length(code.length)),
            Type::Call(code) => (false, None, length(code.length)),
            Type::FragmentSms(code) => (false, None, length(code.length)),
            Type::FirebaseSms(code) => (false, None, length(code.length)),
            Type::EmailCode(code) => (
                false,
                Some(code.email_pattern.clone()),
                length(code.length),
            ),
            Type::SetUpEmailRequired(_) => return Err(Error::LoginEmailSetupRequired),
            _ => (false, None, None),
        };
        *self.pending.lock().await = Some(PendingSignIn {
            phone: phone.to_string(),
            code_hash: sent.phone_code_hash,
            password: None,
        });
        Ok(SentCode {
            in_app,
            by_email,
            length,
            can_resend: sent.next_type.is_some(),
        })
    }

    pub async fn sign_in(&self, code: &str, by_email: bool) -> Result<SignIn, Error> {
        let (phone_number, phone_code_hash) = self.pending_code().await?;
        let email = by_email.then(|| {
            tl::enums::EmailVerification::Code(tl::types::EmailVerificationCode {
                code: code.to_string(),
            })
        });
        let result = self
            .call(
                None,
                &tl::functions::auth::SignIn {
                    phone_number,
                    phone_code_hash,
                    phone_code: (!by_email).then(|| code.to_string()),
                    email_verification: email,
                },
            )
            .await;
        match result {
            Ok(tl::enums::auth::Authorization::Authorization(_)) => {
                *self.pending.lock().await = None;
                Ok(SignIn::Done)
            }
            Ok(tl::enums::auth::Authorization::SignUpRequired(_)) => Err(Error::NotRegistered),
            Err(error) if error.is("SESSION_PASSWORD_NEEDED") => {
                let hint = self.load_password_challenge().await?;
                Ok(SignIn::PasswordNeeded { hint })
            }
            Err(error) => Err(error.into()),
        }
    }

    /// Telegram accepts each challenge once, so every attempt needs a new one.
    async fn load_password_challenge(&self) -> Result<Option<String>, Error> {
        let tl::enums::account::Password::Password(password) = self
            .invoke(&tl::functions::account::GetPassword {})
            .await?;
        let hint = password.hint.clone();
        if let Some(pending) = self.pending.lock().await.as_mut() {
            pending.password = Some(password);
        }
        Ok(hint)
    }

    pub async fn check_password(&self, password: &str) -> Result<(), Error> {
        let mut attempt = 1;
        loop {
            match self.try_password(password).await? {
                Err(SignInError::Other(error))
                    if attempt < CONNECTION_ATTEMPTS && is_connection_lost(&error) =>
                {
                    sleep(RECONNECT_DELAY * attempt).await;
                    attempt += 1;
                }
                Ok(()) => {
                    *self.pending.lock().await = None;
                    return Ok(());
                }
                Err(SignInError::InvalidPassword(_)) => return Err(Error::PasswordInvalid),
                Err(SignInError::Other(error)) => return Err(error.into()),
                Err(error) => return Err(Error::Telegram(error.to_string())),
            }
        }
    }

    async fn try_password(&self, password: &str) -> Result<Result<(), SignInError>, Error> {
        let taken = match self.pending.lock().await.as_mut() {
            Some(pending) => pending.password.take(),
            None => return Err(Error::SignInNotStarted),
        };
        let challenge = match taken {
            Some(challenge) => challenge,
            None => {
                self.load_password_challenge().await?;
                self.pending
                    .lock()
                    .await
                    .as_mut()
                    .and_then(|pending| pending.password.take())
                    .ok_or(Error::SignInNotStarted)?
            }
        };
        if challenge.current_algo.is_none() || challenge.srp_id.is_none() {
            return Err(Error::Telegram("unsupported password challenge".into()));
        }
        let check = self
            .client
            .check_password(PasswordToken::new(challenge), password.as_bytes());
        match timeout(REQUEST_TIMEOUT, check).await {
            Ok(result) => Ok(result.map(|_| ())),
            Err(_) => Err(Error::Network("no answer from Telegram".into())),
        }
    }

    pub async fn sign_out(&self) -> Result<(), Error> {
        match self.invoke(&tl::functions::auth::LogOut {}).await {
            Ok(_) | Err(Error::SessionInvalid) => Ok(()),
            Err(error) => Err(error),
        }
    }

    pub async fn account(&self) -> Result<Account, Error> {
        let users = self
            .invoke(&tl::functions::users::GetUsers {
                id: vec![tl::enums::InputUser::UserSelf],
            })
            .await?;
        let Some(tl::enums::User::User(user)) = users.into_iter().next() else {
            return Err(Error::SessionInvalid);
        };
        let name = [user.first_name, user.last_name]
            .into_iter()
            .flatten()
            .collect::<Vec<_>>()
            .join(" ");
        Ok(Account {
            id: user.id,
            name,
            phone: user.phone,
            username: user.username,
            premium: user.premium,
        })
    }

    // Files in Saved Messages

    /// Lists this app's documents (those whose name starts with `prefix`) that are newer than
    /// message `after`, oldest first.
    pub async fn list(&self, prefix: &str, after: i32) -> Result<Vec<Document>, Error> {
        let mut found = Vec::new();
        let mut before = 0;
        loop {
            let messages = self
                .invoke(&tl::functions::messages::Search {
                    peer: tl::enums::InputPeer::PeerSelf,
                    q: String::new(),
                    from_id: None,
                    saved_peer_id: None,
                    saved_reaction: None,
                    top_msg_id: None,
                    filter: tl::enums::MessagesFilter::InputMessagesFilterDocument,
                    min_date: 0,
                    max_date: 0,
                    offset_id: before,
                    add_offset: 0,
                    limit: SEARCH_PAGE,
                    max_id: 0,
                    min_id: after,
                    hash: 0,
                })
                .await?;
            let messages = into_messages(messages);
            let Some(oldest) = messages.iter().map(tl::enums::Message::id).min() else {
                break;
            };
            found.extend(
                messages
                    .into_iter()
                    .filter_map(StoredFile::from_message)
                    .filter(|file| file.message_id > after && file.name.starts_with(prefix))
                    .map(|file| Document {
                        message_id: file.message_id,
                        size: file.document.size,
                        date: file.document.date,
                        name: file.name,
                    }),
            );
            if oldest <= after.saturating_add(1) || (before != 0 && oldest >= before) {
                break;
            }
            before = oldest;
        }
        found.sort_by_key(|document| document.message_id);
        found.dedup_by_key(|document| document.message_id);
        Ok(found)
    }

    /// Uploads `length` bytes of the file at `path`, starting at `offset`, and returns the ID of
    /// the message in Saved Messages that holds them. `name` must be unique.
    pub async fn upload(
        &self,
        transfer: u32,
        path: &Path,
        offset: u64,
        length: u64,
        name: &str,
        caption: &str,
    ) -> Result<i32, Error> {
        if length == 0 {
            return Err(Error::Telegram("empty file".into()));
        }
        let registered = register(transfer);
        let transfer = &registered.transfer;
        let file_id = random_i64()?;
        let parts = i32::try_from(length.div_ceil(PART_SIZE))
            .map_err(|_| Error::Telegram("file too large".into()))?;
        let big = length > BIG_FILE;

        stream::iter(0..parts)
            .map(|part| async move {
                let start = u64::from(part.unsigned_abs()) * PART_SIZE;
                let size = PART_SIZE.min(length - start);
                let bytes = read_range(path, offset + start, size).await?;
                self.upload_part(transfer, file_id, part, parts, big, bytes)
                    .await?;
                transfer.add(size);
                Ok::<_, Error>(())
            })
            .buffer_unordered(PARALLEL_PARTS)
            .try_collect::<Vec<_>>()
            .await?;
        transfer.check()?;

        let file: tl::enums::InputFile = if big {
            tl::types::InputFileBig {
                id: file_id,
                parts,
                name: name.to_string(),
            }
            .into()
        } else {
            tl::types::InputFile {
                id: file_id,
                parts,
                name: name.to_string(),
                md5_checksum: String::new(),
            }
            .into()
        };
        self.send_document(file, name, caption).await
    }

    async fn upload_part(
        &self,
        transfer: &Transfer,
        file_id: i64,
        file_part: i32,
        file_total_parts: i32,
        big: bool,
        bytes: Vec<u8>,
    ) -> Result<(), Error> {
        let small = tl::functions::upload::SaveFilePart {
            file_id,
            file_part,
            bytes,
        };
        let mut attempt = 1;
        loop {
            transfer.check()?;
            let result = if big {
                self.call(
                    None,
                    &tl::functions::upload::SaveBigFilePart {
                        file_id,
                        file_part,
                        file_total_parts,
                        bytes: small.bytes.clone(),
                    },
                )
                .await
            } else {
                self.call(None, &small).await
            };
            match result {
                Ok(true) => return Ok(()),
                Ok(false) if attempt >= PART_ATTEMPTS => {
                    return Err(Error::Telegram("a part was refused".into()));
                }
                Ok(false) => {}
                Err(error) => wait_or_give_up(error, attempt).await?,
            }
            attempt += 1;
        }
    }

    async fn send_document(
        &self,
        file: tl::enums::InputFile,
        name: &str,
        caption: &str,
    ) -> Result<i32, Error> {
        let random_id = random_i64()?;
        let request = tl::functions::messages::SendMedia {
            silent: true,
            background: false,
            clear_draft: false,
            noforwards: false,
            update_stickersets_order: false,
            invert_media: false,
            allow_paid_floodskip: false,
            peer: tl::enums::InputPeer::PeerSelf,
            reply_to: None,
            media: tl::types::InputMediaUploadedDocument {
                nosound_video: false,
                force_file: true,
                spoiler: false,
                file,
                thumb: None,
                mime_type: "application/octet-stream".to_string(),
                attributes: vec![
                    tl::types::DocumentAttributeFilename {
                        file_name: name.to_string(),
                    }
                    .into(),
                ],
                stickers: None,
                video_cover: None,
                video_timestamp: None,
                ttl_seconds: None,
            }
            .into(),
            message: caption.to_string(),
            random_id,
            reply_markup: None,
            entities: None,
            schedule_date: None,
            schedule_repeat_period: None,
            send_as: None,
            quick_reply_shortcut: None,
            effect: None,
            allow_paid_stars: None,
            suggested_post: None,
        };
        let mut attempt = 1;
        loop {
            match self.call(None, &request).await {
                Ok(updates) => {
                    if let Some(id) = sent_message_id(&updates, random_id) {
                        return Ok(id);
                    }
                    return self.find_recent(name).await;
                }
                // An earlier attempt went through but its answer was lost.
                Err(error) if error.is("RANDOM_ID_DUPLICATE") => {
                    return self.find_recent(name).await;
                }
                Err(error) => wait_or_give_up(error, attempt).await?,
            }
            attempt += 1;
        }
    }

    async fn find_recent(&self, name: &str) -> Result<i32, Error> {
        let messages = self
            .invoke(&tl::functions::messages::GetHistory {
                peer: tl::enums::InputPeer::PeerSelf,
                offset_id: 0,
                offset_date: 0,
                add_offset: 0,
                limit: SEARCH_PAGE,
                max_id: 0,
                min_id: 0,
                hash: 0,
            })
            .await?;
        into_messages(messages)
            .into_iter()
            .filter_map(StoredFile::from_message)
            .find(|file| file.name == name)
            .map(|file| file.message_id)
            .ok_or_else(|| Error::Telegram("the upload was not confirmed".into()))
    }

    async fn stored_file(&self, message_id: i32) -> Result<StoredFile, Error> {
        let messages = self
            .invoke(&tl::functions::messages::GetMessages {
                id: vec![tl::types::InputMessageId { id: message_id }.into()],
            })
            .await?;
        into_messages(messages)
            .into_iter()
            .filter_map(StoredFile::from_message)
            .find(|file| file.message_id == message_id)
            .ok_or(Error::FileMissing)
    }

    /// Writes `length` bytes of the stored file, from `offset`, to the start of a new file at
    /// `path`. `offset` must be a multiple of 512 KiB. A `length` of `None` means to the end.
    pub async fn download(
        &self,
        transfer: u32,
        message_id: i32,
        offset: u64,
        length: Option<u64>,
        path: &Path,
    ) -> Result<u64, Error> {
        if !offset.is_multiple_of(PART_SIZE) {
            return Err(Error::Telegram("unaligned download".into()));
        }
        let registered = register(transfer);
        let transfer = &registered.transfer;
        let stored = self.stored_file(message_id).await?;
        let size = u64::try_from(stored.document.size).unwrap_or_default();
        let available = size.saturating_sub(offset);
        let length = length.unwrap_or(available).min(available);
        let location = Mutex::new(stored);

        let mut output = tokio::fs::File::create(path).await?;
        let mut parts = stream::iter(0..length.div_ceil(PART_SIZE))
            .map(|part| {
                let location = &location;
                async move {
                    let start = part * PART_SIZE;
                    let expected = PART_SIZE.min(length - start);
                    let mut bytes = self
                        .download_part(
                            transfer,
                            message_id,
                            location,
                            offset + start,
                            part_limit(expected),
                        )
                        .await?;
                    if (bytes.len() as u64) < expected {
                        return Err(Error::Telegram("the download was cut short".into()));
                    }
                    bytes.truncate(usize::try_from(expected).unwrap_or(usize::MAX));
                    Ok::<_, Error>(bytes)
                }
            })
            .buffered(PARALLEL_PARTS);
        while let Some(bytes) = parts.try_next().await? {
            transfer.check()?;
            output.write_all(&bytes).await?;
            transfer.add(bytes.len() as u64);
        }
        output.flush().await?;
        output.sync_all().await?;
        Ok(length)
    }

    async fn download_part(
        &self,
        transfer: &Transfer,
        message_id: i32,
        stored: &Mutex<StoredFile>,
        offset: u64,
        limit: i32,
    ) -> Result<Vec<u8>, Error> {
        let offset = i64::try_from(offset).map_err(|_| Error::FileMissing)?;
        let mut attempt = 1;
        loop {
            transfer.check()?;
            let (dc, location) = {
                let stored = stored.lock().await;
                (stored.document.dc_id, stored.location())
            };
            let result = self
                .call(
                    Some(dc),
                    &tl::functions::upload::GetFile {
                        precise: false,
                        cdn_supported: false,
                        location,
                        offset,
                        limit,
                    },
                )
                .await;
            match result {
                Ok(tl::enums::upload::File::File(file)) => return Ok(file.bytes),
                Ok(tl::enums::upload::File::CdnRedirect(_)) => {
                    return Err(Error::Telegram("unexpected CDN file".into()));
                }
                Err(InvocationError::Rpc(rpc))
                    if attempt < PART_ATTEMPTS && rpc.name == "AUTH_KEY_UNREGISTERED" =>
                {
                    self.copy_auth_to(dc).await?;
                }
                Err(InvocationError::Rpc(rpc)) if attempt < PART_ATTEMPTS && rpc.code == 303 => {
                    if let Some(dc) = rpc.value.and_then(|dc| i32::try_from(dc).ok()) {
                        stored.lock().await.document.dc_id = dc;
                    }
                }
                Err(error) if attempt < PART_ATTEMPTS && error.is("FILE_REFERENCE_*") => {
                    let fresh = self.stored_file(message_id).await?;
                    stored.lock().await.document.file_reference = fresh.document.file_reference;
                }
                Err(error) => wait_or_give_up(error, attempt).await?,
            }
            attempt += 1;
        }
    }

    /// Files can live in another data centre than the account, which then needs signing in too.
    async fn copy_auth_to(&self, dc: i32) -> Result<(), Error> {
        let mut copied = self.copied_auth.lock().await;
        let home = self
            .session
            .home_dc_id()
            .map_err(|_| Error::SessionInvalid)?;
        if dc == home {
            return Err(Error::SessionInvalid);
        }
        if copied.contains(&dc) {
            return Ok(());
        }
        let tl::enums::auth::ExportedAuthorization::Authorization(exported) = self
            .invoke(&tl::functions::auth::ExportAuthorization { dc_id: dc })
            .await?;
        self.call(
            Some(dc),
            &tl::functions::auth::ImportAuthorization {
                id: exported.id,
                bytes: exported.bytes,
            },
        )
        .await?;
        copied.push(dc);
        Ok(())
    }

    /// Messages that are already gone are ignored by Telegram.
    pub async fn delete(&self, message_ids: &[i32]) -> Result<(), Error> {
        for batch in message_ids.chunks(100) {
            self.invoke(&tl::functions::messages::DeleteMessages {
                revoke: true,
                id: batch.to_vec(),
            })
            .await?;
        }
        Ok(())
    }
}

struct StoredFile {
    message_id: i32,
    name: String,
    document: tl::types::Document,
}

impl StoredFile {
    fn from_message(message: tl::enums::Message) -> Option<Self> {
        let tl::enums::Message::Message(message) = message else {
            return None;
        };
        let Some(tl::enums::MessageMedia::Document(media)) = message.media else {
            return None;
        };
        let Some(tl::enums::Document::Document(document)) = media.document else {
            return None;
        };
        let name = document.attributes.iter().find_map(|attribute| {
            if let tl::enums::DocumentAttribute::Filename(name) = attribute {
                Some(name.file_name.clone())
            } else {
                None
            }
        })?;
        Some(Self {
            message_id: message.id,
            name,
            document,
        })
    }

    fn location(&self) -> tl::enums::InputFileLocation {
        tl::types::InputDocumentFileLocation {
            id: self.document.id,
            access_hash: self.document.access_hash,
            file_reference: self.document.file_reference.clone(),
            thumb_size: String::new(),
        }
        .into()
    }
}

fn into_messages(messages: tl::enums::messages::Messages) -> Vec<tl::enums::Message> {
    use tl::enums::messages::Messages;
    match messages {
        Messages::Messages(messages) => messages.messages,
        Messages::Slice(messages) => messages.messages,
        Messages::ChannelMessages(messages) => messages.messages,
        Messages::NotModified(_) => Vec::new(),
    }
}

fn sent_message_id(updates: &tl::enums::Updates, random_id: i64) -> Option<i32> {
    let updates = match updates {
        tl::enums::Updates::Updates(updates) => &updates.updates,
        tl::enums::Updates::Combined(updates) => &updates.updates,
        tl::enums::Updates::UpdateShortSentMessage(sent) => return Some(sent.id),
        _ => return None,
    };
    updates.iter().find_map(|update| match update {
        tl::enums::Update::MessageId(sent) if sent.random_id == random_id => Some(sent.id),
        _ => None,
    })
}

fn is_connection_lost(error: &InvocationError) -> bool {
    match error {
        InvocationError::Io(error) => error.kind() != std::io::ErrorKind::TimedOut,
        InvocationError::Dropped(_) | InvocationError::Transport(_) => true,
        _ => false,
    }
}

/// Sleeps before the next attempt, or returns the error when trying again cannot help.
async fn wait_or_give_up(error: InvocationError, attempt: u32) -> Result<(), Error> {
    let delay = match &error {
        _ if attempt >= PART_ATTEMPTS => return Err(error.into()),
        InvocationError::Rpc(rpc) if rpc.code == 420 => match rpc.value {
            Some(seconds) if seconds <= 300 => Duration::from_secs(u64::from(seconds) + 1),
            _ => return Err(error.into()),
        },
        InvocationError::Rpc(rpc) if rpc.code < 500 && rpc.code >= 0 => return Err(error.into()),
        InvocationError::Session(_) | InvocationError::InvalidDc => return Err(error.into()),
        _ => Duration::from_secs(u64::from(attempt) * 2),
    };
    log::info!("Telegram request failed, trying again in {delay:?}: {error}");
    sleep(delay).await;
    Ok(())
}

async fn read_range(path: &Path, offset: u64, length: u64) -> Result<Vec<u8>, Error> {
    let mut file = tokio::fs::File::open(path).await?;
    file.seek(SeekFrom::Start(offset)).await?;
    let mut bytes = Vec::with_capacity(usize::try_from(length).unwrap_or_default());
    file.take(length).read_to_end(&mut bytes).await?;
    if (bytes.len() as u64) < length {
        return Err(Error::File(std::io::ErrorKind::UnexpectedEof.into()));
    }
    Ok(bytes)
}

fn random_i64() -> Result<i64, Error> {
    let mut bytes = [0; 8];
    getrandom::fill(&mut bytes).map_err(|error| Error::Telegram(error.to_string()))?;
    Ok(i64::from_le_bytes(bytes))
}

/// How much to ask for to get `needed` bytes. Telegram wants a power of two here, from 4 KiB.
fn part_limit(needed: u64) -> i32 {
    let limit = needed.next_power_of_two().clamp(4096, PART_SIZE);
    i32::try_from(limit).unwrap_or(512 * 1024)
}

#[cfg(test)]
mod tests {
    use super::part_limit;

    #[test]
    fn asks_for_little_when_little_is_needed() {
        assert_eq!(part_limit(9), 4096);
        assert_eq!(part_limit(4096), 4096);
        assert_eq!(part_limit(4097), 8192);
        assert_eq!(part_limit(400_000), 512 * 1024);
        assert_eq!(part_limit(512 * 1024), 512 * 1024);
    }
}
