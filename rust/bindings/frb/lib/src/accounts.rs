use flutter_rust_bridge::frb;

pub mod types;
pub use types::{AccountsClient, AccountsClientConfig, AccountsError};

use crate::session::Session;
use vault_accounts::auth;
use vault_core::crypto::{Key, SecretVec};
use types::{KeyAttributes, PqKeyAttributes};

#[frb(sync)]
pub fn create_accounts_client(
    config: AccountsClientConfig,
) -> Result<AccountsClient, AccountsError> {
    Ok(AccountsClient(vault_accounts::AccountsClient::new(
        vault_accounts::AccountsClientConfig {
            origin: config.origin,
            client_package: config.client_package,
            client_version: config.client_version,
            user_agent: config.user_agent,
            auth_token: None,
        },
    )?))
}

/// Protects the account's keys with a new password, without telling a server.
pub fn change_password_locally(
    password: String,
    master_key: Vec<u8>,
    key_attributes: KeyAttributes,
) -> Result<KeyAttributes, AccountsError> {
    let master_key = Key::try_from(SecretVec::new(master_key))
        .map_err(|error| vault_accounts::Error::InvalidInput(error.to_string()))?;
    let (updated, _) =
        auth::generate_key_attributes_for_new_password(&master_key, &key_attributes, &password)?;
    Ok(updated)
}

pub async fn request_pq_key(session: &Session) -> Result<Option<PqKeyAttributes>, AccountsError> {
    Ok(vault_accounts::pq::request_pq_key(session.as_ref()).await?)
}

#[frb(sync)]
pub fn free_storage(
    total_storage: i64,
    used_storage: i64,
    user_usage: i64,
    member_limit: Option<i64>,
) -> i64 {
    vault_accounts::details::free_storage(total_storage, used_storage, user_usage, member_limit)
}
