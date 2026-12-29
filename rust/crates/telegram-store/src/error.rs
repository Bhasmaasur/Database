use std::io;

use grammers_mtsender::{InvocationError, RpcError};

#[derive(Debug, thiserror::Error)]
pub enum Error {
    #[error("The API ID or API hash is wrong")]
    ApiCredentialsInvalid,
    #[error("The phone number is not valid")]
    PhoneNumberInvalid,
    #[error("This phone number is banned from Telegram")]
    PhoneNumberBanned,
    #[error("There is no Telegram account for this phone number")]
    NotRegistered,
    #[error("The login code is wrong")]
    CodeInvalid,
    #[error("The login code has expired")]
    CodeExpired,
    #[error("The Telegram password is wrong")]
    PasswordInvalid,
    #[error("Telegram wants a login email to be set up in the official app first")]
    LoginEmailSetupRequired,
    #[error("Telegram asks to wait {seconds} seconds")]
    FloodWait { seconds: u32 },
    #[error("The Telegram session is no longer valid")]
    SessionInvalid,
    #[error("Start the sign-in first")]
    SignInNotStarted,
    #[error("The file is no longer in Saved Messages")]
    FileMissing,
    #[error("Cancelled")]
    Cancelled,
    #[error("Could not reach Telegram: {0}")]
    Network(String),
    #[error("File error: {0}")]
    File(#[from] io::Error),
    #[error("Telegram error: {0}")]
    Telegram(String),
}

impl From<InvocationError> for Error {
    fn from(error: InvocationError) -> Self {
        match error {
            InvocationError::Rpc(rpc) => rpc.into(),
            InvocationError::Io(error) => Self::Network(error.to_string()),
            InvocationError::Dropped(reason) => Self::Network(reason.to_string()),
            InvocationError::Transport(error) => Self::Network(error.to_string()),
            error => Self::Telegram(error.to_string()),
        }
    }
}

impl From<RpcError> for Error {
    fn from(rpc: RpcError) -> Self {
        match rpc.name.as_str() {
            "API_ID_INVALID" | "API_ID_PUBLISHED_FLOOD" | "CONNECTION_API_ID_INVALID" => {
                Self::ApiCredentialsInvalid
            }
            "PHONE_NUMBER_INVALID" => Self::PhoneNumberInvalid,
            "PHONE_NUMBER_BANNED" | "USER_DEACTIVATED" | "USER_DEACTIVATED_BAN" => {
                Self::PhoneNumberBanned
            }
            "PHONE_NUMBER_UNOCCUPIED" => Self::NotRegistered,
            "PHONE_CODE_EXPIRED" => Self::CodeExpired,
            "PHONE_CODE_INVALID" | "PHONE_CODE_EMPTY" => Self::CodeInvalid,
            "PASSWORD_HASH_INVALID" => Self::PasswordInvalid,
            "AUTH_KEY_UNREGISTERED" | "AUTH_KEY_INVALID" | "AUTH_KEY_DUPLICATED"
            | "SESSION_REVOKED" | "SESSION_EXPIRED" => Self::SessionInvalid,
            name if rpc.code == 420 || name.starts_with("FLOOD_WAIT") => Self::FloodWait {
                seconds: rpc.value.unwrap_or(60),
            },
            name => Self::Telegram(format!("{} {name}", rpc.code)),
        }
    }
}
