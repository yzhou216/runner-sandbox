// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Part of a file that a run may start

use std::{
    path::PathBuf,
    sync::{
        Arc,
        atomic::{AtomicU64, Ordering},
    },
};

use crate::back::Clip;

/// Part of a file that a run of an audio or video cue may start.  Two asks
/// are the same where they differ only in whether a devamp cue has let the
/// clip go on from its loop, since the sound made ready ahead plays either,
/// and its voice takes the loop away when the run reaches its last pass.
#[derive(Clone)]
pub(in crate::back::audio) struct Wanted {
    pub(in crate::back::audio) path: PathBuf,
    pub(in crate::back::audio) clip: Clip,
    played: Played,
}

/// Seconds of its clip that a run has played, which the interface thread
/// keeps up to date for the thread that opens a file for the run, so that
/// the sound starts where the run has reached by the time the file is open
#[derive(Clone, Default)]
struct Played(Arc<AtomicU64>);

impl Wanted {
    /// Returns the ask for a sound that starts at the start of its clip
    pub(in crate::back::audio) fn new(path: PathBuf, clip: Clip) -> Self {
        Self {
            path,
            clip,
            played: Played::default(),
        }
    }

    /// Tells every holder of this ask, the thread that opens its file among
    /// them, that the run has played `seconds` of its clip
    pub(super) fn reach(&self, seconds: f64) {
        self.played.0.store(seconds.to_bits(), Ordering::Relaxed);
    }

    /// Returns the seconds of its clip that the run has played, as last told
    pub(super) fn reached(&self) -> f64 {
        f64::from_bits(self.played.0.load(Ordering::Relaxed))
    }
}

impl PartialEq for Wanted {
    fn eq(&self, other: &Self) -> bool {
        self.path == other.path && self.clip.unreleased() == other.clip.unreleased()
    }
}
