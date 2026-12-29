use std::path::Path;

use flutter_rust_bridge::frb;

#[frb(non_opaque)]
pub enum TelegramError {
    ApiCredentialsInvalid,
    PhoneNumberInvalid,
    PhoneNumberBanned,
    NotRegistered,
    CodeInvalid,
    CodeExpired,
    PasswordInvalid,
    LoginEmailSetupRequired,
    FloodWait { seconds: u32 },
    SessionInvalid,
    FileMissing,
    Cancelled,
    Network { message: String },
    Other { message: String },
}

impl From<telegram_store::Error> for TelegramError {
    fn from(error: telegram_store::Error) -> Self {
        use telegram_store::Error;
        match error {
            Error::ApiCredentialsInvalid => Self::ApiCredentialsInvalid,
            Error::PhoneNumberInvalid => Self::PhoneNumberInvalid,
            Error::PhoneNumberBanned => Self::PhoneNumberBanned,
            Error::NotRegistered => Self::NotRegistered,
            Error::CodeInvalid => Self::CodeInvalid,
            Error::CodeExpired => Self::CodeExpired,
            Error::PasswordInvalid => Self::PasswordInvalid,
            Error::LoginEmailSetupRequired => Self::LoginEmailSetupRequired,
            Error::FloodWait { seconds } => Self::FloodWait { seconds },
            Error::SessionInvalid => Self::SessionInvalid,
            Error::FileMissing => Self::FileMissing,
            Error::Cancelled => Self::Cancelled,
            Error::Network(message) => Self::Network { message },
            error => Self::Other {
                message: error.to_string(),
            },
        }
    }
}

#[frb(non_opaque)]
pub struct TelegramSentCode {
    pub in_app: bool,
    pub by_email: Option<String>,
    pub length: Option<u32>,
    pub can_resend: bool,
}

impl From<telegram_store::SentCode> for TelegramSentCode {
    fn from(sent: telegram_store::SentCode) -> Self {
        Self {
            in_app: sent.in_app,
            by_email: sent.by_email,
            length: sent.length,
            can_resend: sent.can_resend,
        }
    }
}

#[frb(non_opaque)]
pub enum TelegramSignIn {
    Done,
    PasswordNeeded { hint: Option<String> },
}

#[frb(non_opaque)]
pub struct TelegramAccount {
    pub id: i64,
    pub name: String,
    pub phone: Option<String>,
    pub username: Option<String>,
    pub premium: bool,
}

#[frb(non_opaque)]
pub struct TelegramDocument {
    pub message_id: i32,
    pub name: String,
    pub size: i64,
    pub date: i32,
}

#[frb(opaque)]
pub struct TelegramClient(telegram_store::Telegram);

impl TelegramClient {
    /// Connects lazily. Async so that it runs inside the bridge's Tokio runtime, which then drives
    /// the connection.
    #[expect(clippy::unused_async, reason = "needs the async runtime")]
    pub async fn open(
        api_id: i32,
        api_hash: String,
        session: Option<String>,
        device: String,
        app_version: String,
    ) -> Result<TelegramClient, TelegramError> {
        Ok(TelegramClient(telegram_store::Telegram::open(
            api_id,
            api_hash,
            session.as_deref(),
            device,
            app_version,
        )?))
    }

    /// Holds the account's keys: only for the phone's secure storage.
    #[frb(sync)]
    pub fn export_session(&self) -> Result<String, TelegramError> {
        Ok(self.0.export_session()?)
    }

    pub async fn is_signed_in(&self) -> Result<bool, TelegramError> {
        Ok(self.0.is_signed_in().await?)
    }

    pub async fn send_code(&self, phone: String) -> Result<TelegramSentCode, TelegramError> {
        Ok(self.0.send_code(&phone).await?.into())
    }

    pub async fn resend_code(&self) -> Result<TelegramSentCode, TelegramError> {
        Ok(self.0.resend_code().await?.into())
    }

    pub async fn sign_in(
        &self,
        code: String,
        by_email: bool,
    ) -> Result<TelegramSignIn, TelegramError> {
        Ok(match self.0.sign_in(&code, by_email).await? {
            telegram_store::SignIn::Done => TelegramSignIn::Done,
            telegram_store::SignIn::PasswordNeeded { hint } => {
                TelegramSignIn::PasswordNeeded { hint }
            }
        })
    }

    pub async fn check_password(&self, password: String) -> Result<(), TelegramError> {
        Ok(self.0.check_password(&password).await?)
    }

    pub async fn sign_out(&self) -> Result<(), TelegramError> {
        Ok(self.0.sign_out().await?)
    }

    pub async fn account(&self) -> Result<TelegramAccount, TelegramError> {
        let account = self.0.account().await?;
        Ok(TelegramAccount {
            id: account.id,
            name: account.name,
            phone: account.phone,
            username: account.username,
            premium: account.premium,
        })
    }

    pub async fn list(
        &self,
        prefix: String,
        after: i32,
    ) -> Result<Vec<TelegramDocument>, TelegramError> {
        Ok(self
            .0
            .list(&prefix, after)
            .await?
            .into_iter()
            .map(|document| TelegramDocument {
                message_id: document.message_id,
                name: document.name,
                size: document.size,
                date: document.date,
            })
            .collect())
    }

    pub async fn upload(
        &self,
        transfer: u32,
        path: String,
        offset: u64,
        length: u64,
        name: String,
        caption: String,
    ) -> Result<i32, TelegramError> {
        Ok(self
            .0
            .upload(transfer, Path::new(&path), offset, length, &name, &caption)
            .await?)
    }

    pub async fn download(
        &self,
        transfer: u32,
        message_id: i32,
        offset: u64,
        length: Option<u64>,
        path: String,
    ) -> Result<u64, TelegramError> {
        Ok(self
            .0
            .download(transfer, message_id, offset, length, Path::new(&path))
            .await?)
    }

    pub async fn delete(&self, message_ids: Vec<i32>) -> Result<(), TelegramError> {
        Ok(self.0.delete(&message_ids).await?)
    }
}

/// Bytes moved so far, or `None` when the transfer is not running.
#[frb(sync)]
pub fn telegram_transfer_progress(transfer: u32) -> Option<u64> {
    telegram_store::progress(transfer)
}

#[frb(sync)]
pub fn telegram_cancel_transfer(transfer: u32) {
    telegram_store::cancel(transfer);
}
