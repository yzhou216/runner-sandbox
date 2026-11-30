// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Sounds made ready ahead of the runs that start them
//!
//! Opening a sound file and decoding its first moments can wait on the
//! disk, as a drive that has gone to sleep makes it wait.  So a thread of
//! its own opens, ahead of time, the sounds that runs may start next, and
//! begins decoding each from the start of its clip.  Starting one of them
//! then waits on nothing.  A sound made ready that no run wants any more is
//! let go, which ends its decoding.  Edits to a clip replace its ask faster
//! than files open, so the thread opens only the newest ask of each cue.
//! A sound that GO finds not ready, as one past the time that the
//! configuration file gives, is opened on a thread of its own at once, as the
//! `hurry` module tells, so that GO waits on no file either.

mod hurry;

use std::{
    collections::HashMap,
    convert::Infallible,
    iter, mem,
    path::PathBuf,
    sync::{Arc, mpsc},
    thread,
};

use itertools::Itertools;

use kira::sound::{
    FromFileError, Sound, SoundData,
    streaming::{StreamingSoundData, StreamingSoundHandle},
};

use super::voice;
use crate::{
    back::{Clip, CueId, items::taken},
    survive,
};
pub(in crate::back::audio) use hurry::Taken;

/// Part of a file that a run of an audio or video cue may start.  Two asks
/// are the same where they differ only in whether a devamp cue has let the
/// clip go on from its loop, since the sound made ready ahead plays either,
/// and its voice takes the loop away when the run reaches its last pass.
#[derive(Clone)]
pub(in crate::back::audio) struct Wanted {
    pub(in crate::back::audio) path: PathBuf,
    pub(in crate::back::audio) clip: Clip,
}

impl PartialEq for Wanted {
    fn eq(&self, other: &Self) -> bool {
        self.path == other.path && self.clip.unreleased() == other.clip.unreleased()
    }
}

pub(in crate::back::audio) struct Preloaded {
    sound: Box<dyn Sound>,
    handle: StreamingSoundHandle<FromFileError>,
}

impl SoundData for Preloaded {
    type Error = Infallible;
    type Handle = StreamingSoundHandle<FromFileError>;

    fn into_sound(self) -> Result<(Box<dyn Sound>, Self::Handle), Self::Error> {
        Ok((self.sound, self.handle))
    }
}

impl Preloaded {
    /// Returns the sound, or why it failed to decode, which drops it and so
    /// ends its decoding
    fn unfailed(mut self) -> Result<Self, String> {
        self.handle
            .pop_error()
            .map_or(Ok(self), |error| Err(crate::back::audio::reason(error)))
    }
}

/// Sound for the thread to make ready
pub(in crate::back::audio) struct Ask {
    pub(in crate::back::audio) cue: CueId,
    pub(in crate::back::audio) wanted: Wanted,
    pub(in crate::back::audio) level: f32,
}

type Made = (CueId, Wanted, Result<Preloaded, String>);

/// Opens the sound of a [`Wanted`] at a level, which a test replaces with
/// one that waits as a slow drive does
type Make = dyn Fn(&Wanted, f32) -> Result<Preloaded, String> + Send + Sync;

pub(in crate::back::audio) struct Preloader {
    asks: mpsc::Sender<Ask>,
    made: mpsc::Receiver<Made>,
    ready: HashMap<CueId, (Wanted, Result<Preloaded, String>)>,
    /// Sounds asked for and not made yet, by cue
    asked: HashMap<CueId, Wanted>,
    make: Arc<Make>,
    /// Sounds that GO waits for, by cue, each with what the thread that
    /// opens it has made once it has
    hurried: HashMap<CueId, (Wanted, Option<Result<Preloaded, String>>)>,
    rush: mpsc::Sender<Made>,
    rushed: mpsc::Receiver<Made>,
}

impl Preloader {
    /// Starts the thread, which runs until the preloader goes
    pub(in crate::back::audio) fn new() -> Self {
        Self::with(preloaded)
    }

    /// Starts the thread as [`Preloader::new`] does, opening each sound
    /// with `make`
    pub(in crate::back::audio) fn with(
        make: impl Fn(&Wanted, f32) -> Result<Preloaded, String> + Send + Sync + 'static,
    ) -> Self {
        let make: Arc<Make> = Arc::new(make);
        let (asks, waiting) = mpsc::channel::<Ask>();
        let (done, made) = mpsc::channel();
        let (rush, rushed) = mpsc::channel();
        let opens = Arc::clone(&make);
        thread::spawn(move || served(&waiting, &done, |wanted, level| opens(wanted, level)));
        Self {
            asks,
            made,
            ready: HashMap::new(),
            asked: HashMap::new(),
            make,
            hurried: HashMap::new(),
            rush,
            rushed,
        }
    }

    /// Takes in the sounds that the thread has made since the last call,
    /// apart from those that are no longer wanted, and lets go of those that
    /// have failed to decode meanwhile, whose decoding would otherwise try
    /// again without pause until a run takes them
    pub(in crate::back::audio) fn collect(&mut self) {
        self.collect_hurried();
        self.made.try_iter().for_each(|(cue, wanted, sound)| {
            if self.asked.get(&cue) == Some(&wanted) {
                self.asked.remove(&cue);
                self.ready.insert(cue, (wanted, sound));
            }
        });
        self.ready = mem::take(&mut self.ready)
            .into_iter()
            .map(|(cue, (wanted, sound))| (cue, (wanted, sound.and_then(Preloaded::unfailed))))
            .collect();
    }

    /// Returns whether a sound is ready for `cue`, to start without waiting
    #[cfg(test)]
    pub(in crate::back::audio) fn ready(&self, cue: CueId) -> bool {
        self.ready.contains_key(&cue)
    }

    /// Returns whether what was made ready for `cue` is a failure
    #[cfg(test)]
    pub(in crate::back::audio) fn failed(&self, cue: CueId) -> bool {
        self.ready
            .get(&cue)
            .is_some_and(|(_, sound)| sound.is_err())
    }

    /// Takes the sound made ready for `cue`, or why it could not be made,
    /// if it is the one that the cue wants now.  A sound made for another
    /// file or clip is let go.
    pub(in crate::back::audio) fn take(
        &mut self,
        cue: CueId,
        wanted: &Wanted,
    ) -> Option<Result<Preloaded, String>> {
        taken(&mut self.ready, &cue, |made| made == wanted)
    }

    /// Makes ready the sounds of `upcoming`, apart from those that are ready
    /// or asked for already, and lets go of any other
    pub(in crate::back::audio) fn want(&mut self, upcoming: Vec<Ask>) {
        let wants = |cue: &CueId, sound: &Wanted| {
            upcoming
                .iter()
                .any(|ask| ask.cue == *cue && ask.wanted == *sound)
        };
        self.ready.retain(|cue, (made, _)| wants(cue, made));
        self.asked.retain(|cue, asked| wants(cue, asked));
        let missing: Vec<Ask> = upcoming
            .into_iter()
            .filter(|ask| !self.ready.contains_key(&ask.cue) && !self.asked.contains_key(&ask.cue))
            .collect();
        missing.into_iter().for_each(|ask| {
            self.asked.insert(ask.cue, ask.wanted.clone());
            // Fails only once the thread has panicked outside the making of
            // a sound, after which GO opens every file itself
            let _ = self.asks.send(ask);
        });
    }
}

pub(in crate::back::audio) fn preloaded(wanted: &Wanted, level: f32) -> Result<Preloaded, String> {
    let data = StreamingSoundData::from_file(&wanted.path).map_err(crate::back::audio::reason)?;
    let (sound, handle) = voice::clipped(data, wanted.clip, 0.0, level)
        .into_sound()
        .map_err(crate::back::audio::reason)?;
    Ok(Preloaded { sound, handle })
}

/// Makes the sound of `ask` with `make`.  A decoder that panics on a damaged
/// file costs that cue its sound, which fails with the reason, and not the
/// thread that opens it.
fn made_by(ask: Ask, make: impl Fn(&Wanted, f32) -> Result<Preloaded, String>) -> Made {
    let sound = survive::survived("sound preloader", || make(&ask.wanted, ask.level))
        .map_err(|reason| format!("internal error: {reason}"))
        .and_then(|made| made);
    (ask.cue, ask.wanted, sound)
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
            let _ = done.send(made_by(ask, &make));
        });
    });
}
