// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Way to read the kept files, which the thread of the keeper answers

use std::{
    path::{Path, PathBuf},
    sync::mpsc,
};

use super::change::Job;
use crate::front::update::show::file::{kept_file, read_kept};

/// Way to read the kept files that the keeper writes.  A file read straight
/// from the disk can lack changes that the thread has yet to make, which
/// brings back older text than the keeper was given, so the thread reads it
/// after every change sent before the asking.
#[derive(Clone)]
pub struct Reader {
    pub(super) unsaved_directory: PathBuf,
    pub(super) jobs: mpsc::Sender<Job>,
}

impl Reader {
    /// Returns the unsaved changes kept for the show in `file`, or for a new
    /// show without one, or none when nothing is kept.  Waits for the
    /// thread of the keeper, so it belongs on a thread of its own.
    pub(in crate::front::update::show) fn read(
        &self,
        file: Option<&Path>,
    ) -> Result<Option<String>, String> {
        self.asked(file)
            .recv()
            .unwrap_or_else(|_| Err("the keeper of unsaved changes has stopped".to_owned()))
    }

    /// Asks the thread for the changes kept for the show in `file`, and
    /// returns the way to its answer
    pub(in crate::front::update::show) fn asked(
        &self,
        file: Option<&Path>,
    ) -> mpsc::Receiver<Result<Option<String>, String>> {
        let kept = kept_file(&self.unsaved_directory, file);
        let (reply, answer) = mpsc::channel();
        let _ = self.jobs.send(Job::After(Box::new(move || {
            let _ = reply.send(read_kept(&kept));
        })));
        answer
    }
}
