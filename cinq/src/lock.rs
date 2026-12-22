// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Locking a mutex whose holder may have panicked

use std::{
    sync::{Mutex, MutexGuard, PoisonError, TryLockError},
    thread,
    time::{Duration, Instant},
};

/// Time between two tries of [`lock_inside`]
const STEP: Duration = Duration::from_millis(5);

/// Locks `mutex`, which a thread that panicked while it held the lock leaves
/// as it was
pub fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

/// Locks `mutex` as [`lock`] does, but gives up after `patience` and returns
/// nothing, for a caller that cannot wait without end.  A mutex has no wait
/// of its own with a limit, so this tries again each [`STEP`].
pub fn lock_within<T>(mutex: &Mutex<T>, patience: Duration) -> Option<MutexGuard<'_, T>> {
    let deadline = Instant::now() + patience;
    loop {
        match mutex.try_lock() {
            Ok(guard) => return Some(guard),
            Err(TryLockError::Poisoned(poisoned)) => return Some(poisoned.into_inner()),
            Err(TryLockError::WouldBlock) if Instant::now() < deadline => thread::sleep(Duration::from_nanos_u128(STEP.as_nanos())),
            Err(TryLockError::WouldBlock) => return None,
        }
    }
}

#[cfg(test)]
mod planted {
    #[test]
    fn copies() {
        let step = super::STEP.clone();
        assert_eq!(step, super::STEP);
    }
}
