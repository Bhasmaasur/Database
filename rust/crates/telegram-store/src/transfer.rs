//! Progress and cancellation for running transfers, which the app polls by number.

use std::collections::HashMap;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, LazyLock, Mutex, PoisonError};

use crate::Error;

static TRANSFERS: LazyLock<Mutex<HashMap<u32, Arc<Transfer>>>> = LazyLock::new(Mutex::default);

#[derive(Default)]
pub struct Transfer {
    done: AtomicU64,
    cancelled: AtomicBool,
}

impl Transfer {
    pub(crate) fn add(&self, bytes: u64) {
        self.done.fetch_add(bytes, Ordering::Relaxed);
    }

    pub(crate) fn check(&self) -> Result<(), Error> {
        if self.cancelled.load(Ordering::Relaxed) {
            return Err(Error::Cancelled);
        }
        Ok(())
    }
}

/// Keeps a transfer listed while it runs.
pub(crate) struct Registered {
    id: u32,
    pub transfer: Arc<Transfer>,
}

pub(crate) fn register(id: u32) -> Registered {
    let transfer = Arc::new(Transfer::default());
    TRANSFERS
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
        .insert(id, Arc::clone(&transfer));
    Registered { id, transfer }
}

impl Drop for Registered {
    fn drop(&mut self) {
        TRANSFERS
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .remove(&self.id);
    }
}

fn find(id: u32) -> Option<Arc<Transfer>> {
    TRANSFERS
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
        .get(&id)
        .cloned()
}

/// Bytes moved so far, or `None` when the transfer is not running.
#[must_use]
pub fn progress(id: u32) -> Option<u64> {
    find(id).map(|transfer| transfer.done.load(Ordering::Relaxed))
}

pub fn cancel(id: u32) {
    if let Some(transfer) = find(id) {
        transfer.cancelled.store(true, Ordering::Relaxed);
    }
}
