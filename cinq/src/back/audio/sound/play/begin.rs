// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Starting the sound of a run on the devices that it plays on

use itertools::Itertools;

use crate::back::{
    Active, Clip, Problem,
    audio::{
        patch::{Gains, Key},
        sound::{
            mixer::Mixers,
            preload::{Preloader, Taken, Wanted},
            voice::{Target, Voice},
        },
    },
};

/// Starts the sound of a run on the first device that `gains` name, from
/// the sound that `preloader` made ready for it where there is one, and
/// returns none while a thread opens the file of one that was not made
/// ready, since opening it here could wait on the disk, and GO may never
/// wait.  The run joins its other devices as threads open their files for
/// them.  A run that starts again, on other devices, has no sound to take,
/// since the sound made ready waits at the start of its clip and is for the
/// next GO of its cue, so it has no sound until its devices join.
pub(super) fn started(
    mixers: &mut Mixers,
    gains: &[(Key, Gains)],
    preloader: Option<&mut Preloader>,
    wanted: Option<&Wanted>,
    active: &Active,
    clip: Clip,
) -> Result<Option<Voice>, String> {
    let wanted = wanted.ok_or_else(|| Problem::NoFile.to_string())?;
    let targets = targets(mixers, gains);
    // With no device to play on, the sound made ready stays for the device
    // that comes to play the run
    let Some(preloader) = preloader.filter(|_| !targets.is_empty()) else {
        return Ok(Some(Voice::empty(active, clip)));
    };
    match preloader.for_go(active.id, active.run, wanted, active.level) {
        Taken::Ready(sound) => Voice::start(targets, sound, active, clip).map(Some),
        Taken::Failed(reason) => Err(reason),
        Taken::Waiting => Ok(None),
    }
}

/// Returns the mixer of each device that `gains` name, in their order,
/// leaving out those that could not open
pub(super) fn targets<'a>(mixers: &'a mut Mixers, gains: &[(Key, Gains)]) -> Vec<Target<'a>> {
    mixers
        .iter_mut()
        .filter_map(|(key, mixer)| {
            let order = gains.iter().position(|(wanted, _)| wanted == key)?;
            let target = Target {
                key: key.clone(),
                mixer: mixer.as_mut().ok()?,
                gains: gains[order].1.clone(),
            };
            Some((order, target))
        })
        .sorted_by_key(|(order, _)| *order)
        .map(|(_, target)| target)
        .collect()
}
