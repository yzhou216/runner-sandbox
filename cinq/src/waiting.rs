// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Polling for what another thread does, as the tests of cinq wait for it

use std::{
    thread,
    time::{Duration, Instant},
};

/// Longest that a test waits for another thread to do what it must, which
/// takes a moment unless the machine is busy
pub const LIMIT: Duration = Duration::from_secs(10);

/// Time between two polls
const STEP: Duration = Duration::from_millis(1);

/// Calls `poll` until it returns something, for `limit` at most, and returns
/// that, or none once the limit has passed
pub fn within<T>(limit: Duration, mut poll: impl FnMut() -> Option<T>) -> Option<T> {
    let deadline = Instant::now() + limit;
    loop {
        if let found @ Some(_) = poll() {
            return found;
        }
        if Instant::now() >= deadline {
            return None;
        }
        thread::sleep(STEP);
    }
}

/// Calls `poll` until it returns something and returns that, and fails the
/// test, saying that `what` did not happen, once [`LIMIT`] has passed
pub fn until<T>(what: &str, poll: impl FnMut() -> Option<T>) -> T {
    within(LIMIT, poll).unwrap_or_else(|| panic!("{what} did not happen within {LIMIT:?}"))
}

#[cfg(test)]
mod tests {
    use std::cell::Cell;

    use super::*;

    #[test]
    fn poll_that_answers_on_its_third_call_gives_its_answer() {
        let calls = Cell::new(0);
        let answer = within(Duration::from_secs(5), || {
            calls.set(calls.get() + 1);
            (calls.get() == 3).then_some("there")
        });
        assert_eq!((answer, calls.get()), (Some("there"), 3));
    }

    #[test]
    fn poll_that_never_answers_ends_at_the_limit() {
        let start = Instant::now();
        assert_eq!(within(Duration::from_millis(30), || None::<()>), None);
        assert!(start.elapsed() >= Duration::from_millis(30));
    }
}
