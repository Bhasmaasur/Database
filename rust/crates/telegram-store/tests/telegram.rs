#![expect(
    clippy::unwrap_used,
    clippy::expect_used,
    reason = "tests"
)]
mod support;

use std::path::PathBuf;

use grammers_tl_types::{Identifiable as _, functions as f};
use support::{API_HASH, API_ID, CODE, PHONE, Server};
use telegram_store::{Error, SignIn, Telegram};

const MIB: usize = 1024 * 1024;

async fn server() -> Server {
    Server::start("127.0.0.1", 0, 0).await
}

fn open(server: &Server, api_id: i32, api_hash: &str) -> Telegram {
    Telegram::open(
        api_id,
        api_hash.into(),
        Some(&server.session("127.0.0.1")),
        "Test phone".into(),
        "1.0".into(),
    )
    .unwrap()
}

async fn signed_in() -> (Server, Telegram) {
    let server = server().await;
    server.state().signed_in = true;
    let telegram = open(&server, API_ID, API_HASH);
    (server, telegram)
}

fn noise(length: usize) -> Vec<u8> {
    let mut x = 0x1234_5678_u32;
    (0..length)
        .map(|_| {
            x ^= x << 13;
            x ^= x >> 17;
            x ^= x << 5;
            x as u8
        })
        .collect()
}

struct Files(tempfile::TempDir);

impl Files {
    fn new() -> Self {
        Self(tempfile::tempdir().unwrap())
    }

    fn path(&self, name: &str) -> PathBuf {
        self.0.path().join(name)
    }

    fn write(&self, name: &str, bytes: &[u8]) -> PathBuf {
        let path = self.path(name);
        std::fs::write(&path, bytes).unwrap();
        path
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn signs_in_with_a_code() {
    let server = server().await;
    let telegram = open(&server, API_ID, API_HASH);
    assert!(!telegram.is_signed_in().await.unwrap());

    let sent = telegram.send_code(PHONE).await.unwrap();
    assert!(sent.in_app && sent.can_resend);
    assert_eq!(sent.length, Some(5));
    assert!(matches!(
        telegram.sign_in("11111", false).await,
        Err(Error::CodeInvalid)
    ));
    let sent = telegram.resend_code().await.unwrap();
    assert!(!sent.in_app && !sent.can_resend);
    assert!(matches!(
        telegram.sign_in(CODE, false).await,
        Ok(SignIn::Done)
    ));

    let account = telegram.account().await.unwrap();
    assert_eq!((account.id, account.name.as_str()), (42, "Test Person"));
    assert!(account.premium);

    // A restart with only the saved text stays signed in.
    let saved = telegram.export_session().unwrap();
    drop(telegram);
    let telegram = Telegram::open(
        API_ID,
        API_HASH.into(),
        Some(&saved),
        "Test phone".into(),
        "1.0".into(),
    )
    .unwrap();
    assert!(telegram.is_signed_in().await.unwrap());

    telegram.sign_out().await.unwrap();
    assert!(!telegram.is_signed_in().await.unwrap());
}

#[tokio::test(flavor = "multi_thread")]
async fn signs_in_with_a_second_password() {
    let server = server().await;
    server.state().needs_password = true;
    server.state().wrong_passwords_left = 1;
    let telegram = open(&server, API_ID, API_HASH);
    telegram.send_code(PHONE).await.unwrap();

    let Ok(SignIn::PasswordNeeded { hint }) = telegram.sign_in(CODE, false).await else {
        panic!("expected to need a password");
    };
    assert_eq!(hint.as_deref(), Some("the usual"));
    assert!(matches!(
        telegram.check_password("wrong").await,
        Err(Error::PasswordInvalid)
    ));
    telegram.check_password("right").await.unwrap();
    assert!(telegram.is_signed_in().await.unwrap());
}

#[tokio::test(flavor = "multi_thread")]
async fn connects_again_after_the_connection_was_closed() {
    let server = server().await;
    server.state().needs_password = true;
    let telegram = open(&server, API_ID, API_HASH);
    telegram.send_code(PHONE).await.unwrap();
    server.hang_up();
    telegram.sign_in(CODE, false).await.unwrap();
    server.hang_up();
    telegram.check_password("right").await.unwrap();
    server.hang_up();
    assert!(telegram.list("db1-", 0).await.unwrap().is_empty());
    server.state().drop_answer_to = Some(f::messages::Search::CONSTRUCTOR_ID);
    assert!(telegram.list("db1-", 0).await.unwrap().is_empty());
}

#[tokio::test(flavor = "multi_thread")]
async fn explains_what_is_wrong_with_the_details() {
    let server = server().await;
    let wrong_id = open(&server, 1, API_HASH).send_code(PHONE).await;
    assert!(matches!(wrong_id, Err(Error::ApiCredentialsInvalid)));
    let wrong_hash = open(&server, API_ID, "bad").send_code(PHONE).await;
    assert!(matches!(wrong_hash, Err(Error::ApiCredentialsInvalid)));
    let wrong_phone = open(&server, API_ID, API_HASH).send_code("+1").await;
    assert!(matches!(wrong_phone, Err(Error::PhoneNumberInvalid)));

    server.state().errors.push((
        f::auth::SendCode::CONSTRUCTOR_ID,
        420,
        "FLOOD_WAIT_86000".into(),
    ));
    let waiting = open(&server, API_ID, API_HASH).send_code(PHONE).await;
    assert!(matches!(waiting, Err(Error::FloodWait { seconds: 86000 })));
}

#[tokio::test(flavor = "multi_thread")]
async fn stores_and_returns_small_and_big_files() {
    let (server, telegram) = signed_in().await;
    let files = Files::new();
    // Below, at and above both the part size and the big-file threshold.
    for length in [1, 512 * 1024, 512 * 1024 + 1, 10 * MIB, 10 * MIB + 7, 23 * MIB] {
        let bytes = noise(length);
        let source = files.write("source", &bytes);
        let name = format!("db1-b-{length}.bin");
        let id = telegram
            .upload(1, &source, 0, length as u64, &name, "caption")
            .await
            .unwrap();
        {
            let state = server.state();
            let stored = state.messages.last().unwrap();
            assert_eq!((stored.id, stored.name.as_str()), (id, name.as_str()));
            assert_eq!(stored.caption, "caption");
            assert!(stored.bytes == bytes);
        }
        let target = files.path("target");
        let written = telegram.download(2, id, 0, None, &target).await.unwrap();
        assert_eq!(written, length as u64);
        assert!(std::fs::read(&target).unwrap() == bytes);
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn moves_only_the_asked_range() {
    let (_server, telegram) = signed_in().await;
    let files = Files::new();
    let bytes = noise(5 * MIB);
    let source = files.write("source", &bytes);
    let id = telegram
        .upload(1, &source, MIB as u64, 3 * MIB as u64 + 5, "db1-b-x", "")
        .await
        .unwrap();
    let uploaded = &bytes[MIB..4 * MIB + 5];

    let target = files.path("target");
    telegram
        .download(2, id, MIB as u64, Some(MIB as u64 + 9), &target)
        .await
        .unwrap();
    assert!(std::fs::read(&target).unwrap() == uploaded[MIB..2 * MIB + 9]);
    let tail = telegram
        .download(2, id, 3 * MIB as u64, Some(MIB as u64), &target)
        .await
        .unwrap();
    assert_eq!(tail, 5);
}

#[tokio::test(flavor = "multi_thread")]
async fn lists_only_its_own_files_across_pages() {
    let (server, telegram) = signed_in().await;
    let mut ours = Vec::new();
    {
        let mut state = server.state();
        for i in 0..250 {
            state.add_text("a private note");
            state.add_document(&format!("holiday{i}.pdf"), vec![1]);
            if i % 2 == 0 {
                ours.push(state.add_document(&format!("db1-s-{i}"), vec![1, 2]));
            }
        }
    }
    let ids = |documents: Vec<telegram_store::Document>| {
        documents
            .iter()
            .map(|document| document.message_id)
            .collect::<Vec<_>>()
    };
    assert_eq!(ids(telegram.list("db1-", 0).await.unwrap()), ours);
    assert_eq!(
        ids(telegram.list("db1-", ours[100]).await.unwrap()),
        ours[101..]
    );
    let last = *ours.last().unwrap();
    assert!(telegram.list("db1-", last + 100).await.unwrap().is_empty());

    telegram.delete(&ours[..120]).await.unwrap();
    assert_eq!(ids(telegram.list("db1-", 0).await.unwrap()), ours[120..]);
}

#[tokio::test(flavor = "multi_thread")]
async fn signs_in_to_the_data_centre_that_has_the_file() {
    let (server, telegram) = signed_in().await;
    let bytes = noise(4 * MIB);
    let id = {
        let mut state = server.state();
        state.files_elsewhere = true;
        state.add_document("db1-b-1", bytes.clone())
    };
    let target = Files::new();
    let target = target.path("target");
    let target = target.with_file_name("");
    std::fs::create_dir_all(&target).unwrap();
    let target = target.join("file");
    telegram.download(1, id, 0, None, &target).await.unwrap();
    assert!(std::fs::read(&target).unwrap() == bytes);
    assert_eq!(
        server
            .state()
            .count(f::auth::ImportAuthorization::CONSTRUCTOR_ID),
        1
    );
}

#[tokio::test(flavor = "multi_thread")]
async fn recovers_from_errors_on_the_way() {
    let (server, telegram) = signed_in().await;
    let files = Files::new();
    let bytes = noise(2 * MIB);
    let source = files.write("source", &bytes);
    {
        let mut state = server.state();
        state.errors = vec![
            (f::upload::SaveFilePart::CONSTRUCTOR_ID, 420, "FLOOD_WAIT_1".into()),
            (f::upload::SaveFilePart::CONSTRUCTOR_ID, 500, "INTERNAL".into()),
            (f::messages::SendMedia::CONSTRUCTOR_ID, 500, "WORKER_BUSY".into()),
            (f::upload::GetFile::CONSTRUCTOR_ID, 400, "FILE_REFERENCE_EXPIRED".into()),
        ];
        // The message is stored but the phone never hears about it.
        state.drop_answer_to = Some(f::messages::SendMedia::CONSTRUCTOR_ID);
    }
    let id = telegram
        .upload(1, &source, 0, bytes.len() as u64, "db1-b-once", "")
        .await
        .unwrap();
    assert_eq!(server.state().messages.len(), 1, "stored exactly once");
    assert_eq!(server.state().messages[0].id, id);

    let target = files.path("target");
    telegram.download(1, id, 0, None, &target).await.unwrap();
    assert!(std::fs::read(&target).unwrap() == bytes);
}

#[tokio::test(flavor = "multi_thread")]
async fn reads_a_few_bytes_in_the_middle() {
    let (server, telegram) = signed_in().await;
    let bytes = noise(3 * 512 * 1024 + 700);
    let id = server.state().add_document("db1-b-1", bytes.clone());
    let files = Files::new();
    let target = files.path("target");
    for (start, length) in [(512 * 1024, 9), (1024 * 1024, 5000), (1536 * 1024, 700)] {
        let read = telegram
            .download(1, id, start as u64, Some(length as u64), &target)
            .await
            .unwrap();
        assert_eq!(read, length as u64);
        assert!(std::fs::read(&target).unwrap() == bytes[start..start + length]);
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn says_when_a_file_was_removed() {
    let (server, telegram) = signed_in().await;
    let id = server.state().add_document("db1-b-1", vec![1]);
    server.state().messages.clear();
    let files = Files::new();
    let missing = telegram.download(1, id, 0, None, &files.path("t")).await;
    assert!(matches!(missing, Err(Error::FileMissing)));
}

#[tokio::test(flavor = "multi_thread")]
async fn can_be_watched_and_cancelled() {
    let (_server, telegram) = signed_in().await;
    let files = Files::new();
    let source = files.write("source", &noise(60 * MIB));
    let upload = telegram.upload(7, &source, 0, 60 * MIB as u64, "db1-b-1", "");
    let cancel = async {
        while telegram_store::progress(7).unwrap_or_default() == 0 {
            tokio::time::sleep(std::time::Duration::from_millis(5)).await;
        }
        telegram_store::cancel(7);
    };
    let (result, ()) = tokio::join!(upload, cancel);
    assert!(matches!(result, Err(Error::Cancelled)));
    assert_eq!(telegram_store::progress(7), None);
}
