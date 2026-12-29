//! Turns a signed-in Telegram session into text and back, so the app can keep it in the phone's
//! secure storage. The text grants access to the account and must never be logged.

use std::collections::HashMap;
use std::net::{SocketAddrV4, SocketAddrV6};

use base64::{Engine as _, engine::general_purpose::STANDARD};
use grammers_session::{Session, SessionData, storages::MemorySession, types::DcOption};
use serde::{Deserialize, Serialize};

use crate::Error;

#[derive(Serialize, Deserialize)]
struct SavedDc {
    id: i32,
    v4: SocketAddrV4,
    v6: SocketAddrV6,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    key: Option<String>,
}

#[derive(Serialize, Deserialize)]
struct SavedSession {
    v: u8,
    home: i32,
    dcs: Vec<SavedDc>,
}

pub fn load(text: Option<&str>) -> Result<MemorySession, Error> {
    let Some(text) = text else {
        return Ok(MemorySession::default());
    };
    let saved: SavedSession = serde_json::from_str(text).map_err(|_| Error::SessionInvalid)?;
    let mut dc_options: HashMap<i32, DcOption> = SessionData::default().dc_options;
    for dc in saved.dcs {
        let auth_key = match dc.key {
            Some(key) => Some(
                STANDARD
                    .decode(key)
                    .ok()
                    .and_then(|key| <[u8; 256]>::try_from(key).ok())
                    .ok_or(Error::SessionInvalid)?,
            ),
            None => None,
        };
        dc_options.insert(
            dc.id,
            DcOption {
                id: dc.id,
                ipv4: dc.v4,
                ipv6: dc.v6,
                auth_key,
            },
        );
    }
    Ok(MemorySession::from(SessionData {
        home_dc: saved.home,
        dc_options,
        ..SessionData::default()
    }))
}

pub fn save(session: &MemorySession) -> Result<String, Error> {
    let home = session.home_dc_id().map_err(|_| Error::SessionInvalid)?;
    let mut dcs = Vec::new();
    // Telegram has data centres 1 to 5; the range leaves room for more.
    for id in 1..=20 {
        if let Some(dc) = session.dc_option(id).map_err(|_| Error::SessionInvalid)? {
            dcs.push(SavedDc {
                id: dc.id,
                v4: dc.ipv4,
                v6: dc.ipv6,
                key: dc.auth_key.map(|key| STANDARD.encode(key)),
            });
        }
    }
    serde_json::to_string(&SavedSession { v: 1, home, dcs }).map_err(|_| Error::SessionInvalid)
}

#[cfg(test)]
mod tests {
    #![expect(clippy::unwrap_used, reason = "tests")]
    use super::*;

    #[tokio::test]
    async fn session_survives_a_round_trip() {
        let session = MemorySession::default();
        session.set_home_dc_id(4).await.unwrap();
        let mut dc = session.dc_option(4).unwrap().unwrap();
        dc.auth_key = Some([7; 256]);
        session.set_dc_option(&dc).await.unwrap();

        let restored = load(Some(&save(&session).unwrap())).unwrap();

        assert_eq!(restored.home_dc_id().unwrap(), 4);
        assert_eq!(
            restored.dc_option(4).unwrap().unwrap().auth_key,
            Some([7; 256])
        );
        assert_eq!(restored.dc_option(1).unwrap().unwrap().auth_key, None);
        assert!(load(Some("nonsense")).is_err());
    }
}
