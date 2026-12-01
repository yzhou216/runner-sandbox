// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Sounds that join a run on a device once a thread has opened their files

use std::time::Duration;

use kira::Tween;

use super::{
    Voice,
    place::{Play, Target, each, placed},
};
use crate::back::{
    Active,
    audio::sound::preload::{Preloader, Taken, Wanted},
};

impl Voice {
    /// Starts the run on `targets` as well, where a thread has opened the
    /// file for a device, from where the first sound of the run has played
    /// to, in the pause state of its other sounds.  A device whose file is
    /// still opening joins on a later sync, and opening it waits for nothing.
    /// The sound starts late by what the run plays on between the last sync
    /// that told the thread where the run was and the sync that finds the
    /// file open.  Where a sound cannot start, returns the reason with the
    /// voice as it was, for the caller to stop.
    pub(in crate::back::audio) fn joined(
        self,
        mut targets: Vec<Target<'_>>,
        preloader: &mut Preloader,
        wanted: &Wanted,
        active: &Active,
    ) -> Result<Self, (String, Self)> {
        let reached = self.reached(active);
        let started = match each(&mut targets, |target| {
            let taken = preloader.for_join(
                (active.id, active.run),
                &target.key,
                wanted,
                (active.level, reached),
            );
            match taken {
                Taken::Ready(sound) => {
                    placed(target, sound).map(|play| Some(self.settled(play, active)))
                }
                Taken::Failed(reason) => Err(reason),
                Taken::Waiting => Ok(None),
            }
        }) {
            Ok(started) => started,
            Err(reason) => return Err((reason, self)),
        };
        Ok(Self {
            plays: self.plays.into_iter().chain(started).collect(),
            ..self
        })
    }

    /// Returns `play`, which a thread opened a moment ago, at the level of
    /// the run and in the state of the other sounds of the voice: paused as
    /// they are, and with no loop where they have none, since the run may
    /// have reached the last pass of its loop in the meantime
    fn settled(&self, mut play: Play, active: &Active) -> Play {
        let now = Tween {
            duration: Duration::ZERO,
            ..Tween::default()
        };
        play.sound.set_volume(active.level, now);
        if self.paused {
            play.sound.pause(Tween::default());
        }
        if !self.looped {
            play.sound.set_loop_region(None);
        }
        play
    }
}
