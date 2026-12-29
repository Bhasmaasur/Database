//! Signs in to Telegram with the user's own API ID and hash, and keeps opaque (already encrypted)
//! files as documents in their Saved Messages.

mod error;
mod session;
mod store;
mod transfer;

pub use error::Error;
pub use store::{Account, Document, SentCode, SignIn, Telegram};
pub use transfer::{cancel, progress};
