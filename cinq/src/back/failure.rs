// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Failures of the file that a cue names
//!
//! The sound, video, and picture outputs, and the loading of files, tell
//! alike why a file cannot be read and mark the cue that names it
//! unplayable.

#[cfg(test)]
mod tests;

use std::{
    io,
    path::{Path, PathBuf},
    sync::mpsc,
    thread,
    time::Duration,
};

use super::{Command, Cue, Media, Stamp, Workspace};
use crate::warn;

/// Longest wait for the stamp of a file, past which the failure is recorded
/// without one, since a file on a mount that has gone can make a stat wait
/// without end and Panic must not wait with it
const STAMP_WAIT: Duration = Duration::from_millis(20);

/// Returns the command that records why the file of `cue` cannot be
/// played, with the stamp that the file has now, so that the failure stays
/// until the file changes, which a read of its header alone could not say
/// it had cured.  A file that does not answer in time has no stamp, which
/// the watch over the files reads as a file to look at again.
pub(super) fn unplayable(workspace: &Workspace, cue: &Cue, reason: String) -> Command {
    let seen = workspace.path(cue).and_then(|path| {
        stamped(path, STAMP_WAIT, |path| {
            Stamp::of(path)?.when_readable(path)
        })
    });
    Command::Loaded {
        cue: cue.id,
        file: cue.file.clone(),
        media: Media::Failed(reason),
        seen,
    }
}

/// Returns what `stamp` makes of `path` on a thread of its own, or none
/// when it has not answered after `wait`.  The thread ends when the stat
/// does.
fn stamped(
    path: PathBuf,
    wait: Duration,
    stamp: impl FnOnce(&Path) -> Option<Stamp> + Send + 'static,
) -> Option<Stamp> {
    let (sender, receiver) = mpsc::channel();
    thread::spawn(move || {
        // Receiver has gone once the wait is over
        let _ = sender.send(stamp(&path));
    });
    receiver.recv_timeout(wait).ok().flatten()
}

/// Tells why a file cannot be read, in the same words for sound, video,
/// and picture files, and without the error number of the operating system
pub(super) fn unreadable(error: io::Error) -> String {
    match error.kind() {
        io::ErrorKind::NotFound => "file not found".to_owned(),
        _ => warn::words(&error),
    }
}
