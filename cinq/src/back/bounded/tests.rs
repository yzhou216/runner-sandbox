// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use std::time::Duration;

use super::Claims;
use crate::waiting;

const WAIT: Duration = Duration::from_secs(5);

#[test]
fn ask_that_answered_leaves_the_key_free_for_the_next() {
    static CLAIMS: Claims<u8> = Claims::new();
    let first = CLAIMS.answered(1, WAIT, "ask", || "one");
    let second = CLAIMS.answered(1, WAIT, "ask", || "two");
    assert_eq!((first, second), (Some("one"), Some("two")));
}

#[test]
fn ask_that_panicked_leaves_the_key_free_for_the_next() {
    static CLAIMS: Claims<u8> = Claims::new();
    let lost = CLAIMS.answered(1, WAIT, "ask", || -> u8 { panic!("a stat that panics") });
    assert_eq!(lost, None);
    // The thread gives the claim back as it unwinds, a moment after the
    // asker has seen that there is no answer
    let later = waiting::until("the key to be free", || {
        CLAIMS.answered(1, WAIT, "ask", || "again")
    });
    assert_eq!(later, "again");
}
