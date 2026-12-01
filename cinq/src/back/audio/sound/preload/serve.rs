// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Opening the sound files that threads open

use std::{iter, sync::mpsc};

use itertools::Itertools;
use kira::sound::{SoundData, streaming::StreamingSoundData};

use super::{Ask, Made, Preloaded, Wanted};
use crate::{back::audio::sound::voice, survive};

/// Opens the sound of `wanted` at the start of its clip, or where the run
/// that `wanted` tells of has played to by now, at `level`
pub(in crate::back::audio) fn preloaded(wanted: &Wanted, level: f32) -> Result<Preloaded, String> {
    let data = StreamingSoundData::from_file(&wanted.path).map_err(crate::back::audio::reason)?;
    // Read after the file has opened, which is what takes the time
    let (sound, handle) = voice::clipped(data, wanted.clip, wanted.reached(), level)
        .into_sound()
        .map_err(crate::back::audio::reason)?;
    Ok(Preloaded { sound, handle })
}

/// Makes the sound of `wanted` with `make`.  A decoder that panics on a
/// damaged file costs that cue its sound, which fails with the reason, and
/// not the thread that opens it.
pub(super) fn made_by(
    wanted: &Wanted,
    level: f32,
    make: impl Fn(&Wanted, f32) -> Result<Preloaded, String>,
) -> Result<Preloaded, String> {
    survive::survived("sound preloader", || make(wanted, level))
        .map_err(|reason| format!("internal error: {reason}"))
        .and_then(|made| made)
}

/// Makes ready the sounds that `waiting` brings and sends them to `done`,
/// taking all that wait in a round and opening only the last ask of each
/// cue, each with `make`.  A decoder that panics on a damaged file costs
/// that cue its sound and not the thread, since a thread that has gone
/// leaves every later sound to a thread of its own at GO.
pub(in crate::back::audio) fn served(
    waiting: &mpsc::Receiver<Ask>,
    done: &mpsc::Sender<Made>,
    make: impl Fn(&Wanted, f32) -> Result<Preloaded, String>,
) {
    iter::from_fn(|| waiting.recv().ok()).for_each(|first| {
        let round: Vec<Ask> = iter::once(first).chain(waiting.try_iter()).collect();
        let latest: Vec<Ask> = round.into_iter().rev().unique_by(|ask| ask.cue).collect();
        latest.into_iter().rev().for_each(|ask| {
            let sound = made_by(&ask.wanted, ask.level, &make);
            let _ = done.send((ask.cue, ask.wanted, sound));
        });
    });
}
