// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Which sound of which run a thread opens

use crate::back::{CueId, audio::patch::Key};

/// Sound of a run that a thread opens: the first, which GO starts the run
/// with, or the one that joins the run on a device
#[derive(Clone, PartialEq, Eq, Hash)]
pub(super) struct Slot {
    cue: CueId,
    run: u32,
    /// Device that the sound joins, or none for the first sound
    device: Option<Key>,
}

impl Slot {
    pub(super) fn first(cue: CueId, run: u32) -> Self {
        Self {
            cue,
            run,
            device: None,
        }
    }

    pub(super) fn joining(cue: CueId, run: u32, device: &Key) -> Self {
        Self {
            cue,
            run,
            device: Some(device.clone()),
        }
    }
}
