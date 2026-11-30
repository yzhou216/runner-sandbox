// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Sounds that GO waits for
//!
//! GO may find the sound of a cue not made ready, as when its file lies past
//! the time that the configuration file sets, or when its first making
//! failed.  Opening the file on the interface thread would wait on the disk,
//! and GO may never wait, so a thread of its own opens it at once, one for
//! each sound, since a thread that waits on a drive that sleeps holds up
//! only the sounds on that drive.  The run starts on the first sync that
//! finds the sound open, which is a tick later at most once the file is.
//!
//! After a long hang the cue time jumps back to the clip start, as the run
//! starts only once the file has opened.  A cue whose clip ends before the
//! file opens never starts.

use std::{sync::Arc, thread};

use super::{Ask, Preloaded, Preloader, Wanted, made_by};
use crate::back::CueId;

/// What GO finds of the sound of a cue
pub(in crate::back::audio) enum Taken {
    /// Sound to start now
    Ready(Preloaded),
    /// Why the sound cannot be made
    Failed(String),
    /// Sound that a thread is still opening
    Waiting,
}

impl Preloader {
    /// Takes the sound for the run of `cue` that GO has fired: the one made
    /// ready ahead, or else the one that a thread has opened for the run.
    /// Where there is neither, a thread starts to open it, as it does where
    /// the sound made ready ahead failed, since its file may have come back
    /// since.  A sound that fails to open on that thread is a failure.  GO
    /// does not wait on the open that the preloader itself has under way for
    /// the same file, so the file may open twice.
    pub(in crate::back::audio) fn for_go(
        &mut self,
        cue: CueId,
        wanted: &Wanted,
        level: f32,
    ) -> Taken {
        if let Some(Ok(sound)) = self.take(cue, wanted) {
            self.hurried.remove(&cue);
            return Taken::Ready(sound);
        }
        let opened = self
            .hurried
            .get(&cue)
            .filter(|(hurried, _)| hurried == wanted)
            .map(|(_, made)| made.is_some());
        match opened {
            Some(true) => self.hurried.remove(&cue).and_then(|(_, made)| made).map_or(
                Taken::Waiting,
                |made| {
                    made.and_then(Preloaded::unfailed)
                        .map_or_else(Taken::Failed, Taken::Ready)
                },
            ),
            Some(false) => Taken::Waiting,
            None => {
                self.hurry(cue, wanted, level);
                Taken::Waiting
            }
        }
    }

    /// Starts a thread that opens the sound of `wanted` for `cue`, which
    /// ends once it has opened it
    fn hurry(&mut self, cue: CueId, wanted: &Wanted, level: f32) {
        let ask = Ask {
            cue,
            wanted: wanted.clone(),
            level,
        };
        let (make, rush) = (Arc::clone(&self.make), self.rush.clone());
        let spawned = thread::Builder::new()
            .name("sound opener".to_owned())
            .spawn(move || {
                // Receiver has gone once the preloader has
                let _ = rush.send(made_by(ask, |wanted, level| make(wanted, level)));
            });
        let failed = spawned
            .err()
            .map(|error| Err(format!("cannot start a thread to open the sound: {error}")));
        self.hurried.insert(cue, (wanted.clone(), failed));
    }

    /// Takes in the sounds that the threads of [`Preloader::for_go`] have
    /// opened since the last call, apart from those that no run waits for
    pub(super) fn collect_hurried(&mut self) {
        self.rushed.try_iter().for_each(|(cue, wanted, sound)| {
            if let Some(slot) = self
                .hurried
                .get_mut(&cue)
                .filter(|(hurried, _)| *hurried == wanted)
            {
                slot.1 = Some(sound);
            }
        });
    }

    /// Lets go of the sounds that GO waited for, and of what the threads that
    /// open them make, for the cues that `wait` refuses, whose runs have
    /// ended
    pub(in crate::back::audio) fn dismiss(&mut self, wait: impl Fn(&CueId) -> bool) {
        self.hurried.retain(|cue, _| wait(cue));
    }

    /// Returns whether a thread is opening a sound that a run waits for,
    /// which the interface looks at again soon, since a sync alone takes the
    /// sound in and starts the run
    pub(in crate::back::audio) fn hurrying(&self) -> bool {
        self.hurried.values().any(|(_, made)| made.is_none())
    }
}
