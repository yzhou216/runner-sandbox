// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Tests of the wording of failures

use std::{
    path::PathBuf,
    time::{Duration, Instant},
};

use super::{stamped, unreadable};
use crate::back::Stamp;

#[test]
fn unreadable_file_is_told_without_its_error_number() {
    // EACCES on POSIX systems, ERROR_ACCESS_DENIED on Windows
    let denied = std::io::Error::from_raw_os_error(if cfg!(windows) { 5 } else { 13 });
    assert_eq!(unreadable(denied), "permission denied");
}

#[test]
fn stat_that_never_answers_gives_no_stamp_within_the_wait() {
    let (_held, blocked) = std::sync::mpsc::channel::<()>();
    let started = Instant::now();
    let seen = stamped(
        PathBuf::from("gone"),
        Duration::from_millis(20),
        move |_| {
            // Waits until the test ends, as a stat on a dead mount does
            let _ = blocked.recv();
            None
        },
    );
    assert_eq!(seen, None);
    assert!(started.elapsed() < Duration::from_secs(5));
}

#[test]
fn quick_stat_keeps_its_stamp() {
    let directory = tempfile::tempdir().expect("a directory");
    let path = directory.path().join("a.wav");
    std::fs::write(&path, b"x").expect("the file can be written");
    let stamp = Stamp::of(&path);
    assert!(stamp.is_some());
    assert_eq!(
        stamped(path, Duration::from_secs(5), |path| Stamp::of(path)),
        stamp
    );
}
