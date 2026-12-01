// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! What happens to a run while its file is still opening on a thread: a stop,
//! a panic, a pause, a second GO, a devamp, the show going, and a file that
//! opens late

use std::{
    sync::{
        Arc,
        atomic::{AtomicUsize, Ordering},
    },
    time::{Duration, Instant},
};

use tempfile::TempDir;

use super::{
    ask_on, collecting,
    devamping::vamp,
    fakes::{Fake, Gate, cues, patch, sounds},
    going::wanted,
    routing::on_both,
    voice::{audio, fired_promising},
};
use crate::{
    back::{
        Audio, Command, CueId, READY_AHEAD, Workspace,
        audio::sound::{
            mixer::{Mix, Mixer},
            opener::Opener,
            preload::{Opened, Preloader, Wanted, opened},
        },
        workspace::tests::GO,
    },
    waiting,
};

/// How long a test watches for a sound that must not start, which is far
/// longer than the threads need to open a file of a tenth of a second
const QUIET: Duration = Duration::from_millis(200);

/// Returns audio with a mixer for the default device, which opens each file
/// with `make`, and the mix that plays it
fn with(
    make: impl Fn(&Wanted) -> Result<Opened, String> + Send + Sync + 'static,
    workspace: &Workspace,
) -> (Audio, Mix) {
    let mut audio = Audio::open(None);
    audio.opener = Opener::with(Fake::default());
    audio.preloader = Preloader::with(make);
    let (mixer, mix) = Mixer::bench(2, 2, 8000, 16);
    audio.mixers.insert(None, Ok(mixer));
    audio.patch = patch(workspace);
    (audio, mix)
}

/// Returns the opening of files that waits for `gate` as a drive that has
/// gone to sleep does, and counts each open that ends in `done`
fn gated_make(
    gate: &Gate,
    done: &Arc<AtomicUsize>,
) -> impl Fn(&Wanted) -> Result<Opened, String> + Send + Sync + 'static {
    let (gate, done) = (gate.clone(), Arc::clone(done));
    move |wanted| {
        gate.pass();
        let made = opened(wanted);
        done.fetch_add(1, Ordering::SeqCst);
        made
    }
}

/// Returns audio on the default device whose files open once `gate` lets
/// them
fn hung(gate: &Gate, done: &Arc<AtomicUsize>, workspace: &Workspace) -> (Audio, Mix) {
    with(gated_make(gate, done), workspace)
}

/// Returns what [`on_both`] does, with files that open once `gate` lets
/// them, and the sound of cue 1 made ready on the first device only, so that
/// GO starts the first device at once and the second waits for its file
fn on_a_and_b(gate: &Gate, done: &Arc<AtomicUsize>) -> (Audio, Workspace, Mix, Mix, TempDir) {
    let (mut audio, workspace, mix_a, mix_b, directory) = on_both();
    audio.preloader = Preloader::with(gated_make(gate, done));
    audio.preloader.want(vec![ask_on(&wanted(&workspace), "a")]);
    collecting(&mut audio.preloader, |preloader| preloader.ready(CueId(1)))
        .expect("the sound is made ready");
    done.store(0, Ordering::SeqCst);
    (audio, workspace, mix_a, mix_b, directory)
}

/// Waits until `count` opens have ended
fn opens(done: &AtomicUsize, count: usize) {
    waiting::until("the opens ending", || {
        (done.load(Ordering::SeqCst) >= count).then_some(())
    });
}

/// Syncs `audio` for as long as [`QUIET`] with `workspace`, and returns the
/// workspace and whether the voice of cue 1 never appeared
fn stayed_silent(audio: &mut Audio, workspace: Workspace) -> (bool, Workspace) {
    let mut workspace = workspace;
    let silent = waiting::quiet_for(QUIET, || {
        workspace = audio.sync(std::mem::take(&mut workspace), READY_AHEAD);
        audio.voices.contains_key(&CueId(1))
    });
    (silent, workspace)
}

/// Syncs `audio` with `workspace` until the voice of cue 1 plays on
/// `devices` devices, and returns the workspace
fn until_playing(audio: &mut Audio, workspace: Workspace, devices: usize) -> Workspace {
    let mut workspace = workspace;
    waiting::until("the sound starting", || {
        workspace = audio.sync(std::mem::take(&mut workspace), READY_AHEAD);
        audio
            .voices
            .get(&CueId(1))
            .is_some_and(|voice| voice.keys().len() == devices)
            .then_some(())
    });
    workspace
}

/// Renders `mixes` for as long as [`QUIET`] and returns whether no sound of
/// cue 1 got past `limit` seconds into its file
fn held_before(audio: &Audio, mixes: &mut [&mut Mix], limit: f64) -> bool {
    waiting::quiet_for(QUIET, || {
        mixes
            .iter_mut()
            .for_each(|mix| mix.render(&mut [0.0_f32; 800]));
        audio.voices[&CueId(1)]
            .positions()
            .iter()
            .any(|place| *place > limit)
    })
}

#[test]
fn stop_while_the_file_opens_starts_no_sound_once_it_has_opened() {
    let (_directory, workspace) = fired_promising(audio(), 0.5, 0.5);
    let (gate, done) = (Gate::closed(), Arc::new(AtomicUsize::new(0)));
    let (mut audio, mut mix) = hung(&gate, &done, &workspace);
    let workspace = audio.sync(workspace, READY_AHEAD);
    let stopped = audio.sync(workspace.apply(Command::Stop(CueId(1))), READY_AHEAD);
    gate.release();
    opens(&done, 1);
    let (silent, _) = stayed_silent(&mut audio, stopped);
    assert!(silent, "the voice appeared after the stop");
    assert_eq!(sounds(&mut mix), 0);
}

#[test]
fn stop_while_the_second_device_opens_ends_the_first_and_never_joins_the_second() {
    let (gate, done) = (Gate::default(), Arc::new(AtomicUsize::new(0)));
    let (mut audio, workspace, mut mix_a, mut mix_b, _directory) = on_a_and_b(&gate, &done);
    gate.close();
    let workspace = (0..3).fold(workspace, |workspace, _| audio.sync(workspace, READY_AHEAD));
    assert_eq!((sounds(&mut mix_a), sounds(&mut mix_b)), (1, 0));
    let stopped = audio.sync(workspace.apply(Command::Stop(CueId(1))), READY_AHEAD);
    gate.release();
    opens(&done, 1);
    let (silent, _) = stayed_silent(&mut audio, stopped);
    assert!(silent);
    assert_eq!((sounds(&mut mix_a), sounds(&mut mix_b)), (0, 0));
}

#[test]
#[ignore = "a panic fades the run out over a second, and a file that opens within it still starts its sound"]
fn panic_while_the_file_opens_starts_no_sound() {
    let (_directory, workspace) = fired_promising(audio(), 2.0, 2.0);
    let (gate, done) = (Gate::closed(), Arc::new(AtomicUsize::new(0)));
    let (mut audio, mut mix) = hung(&gate, &done, &workspace);
    let began = Instant::now();
    let workspace = audio.sync(workspace, READY_AHEAD);
    let panicked = workspace.apply(Command::Panic).apply(Command::Tick(0.25));
    let panicked = audio.sync(panicked, READY_AHEAD);
    assert!(began.elapsed() < Duration::from_secs(2), "a sync waited");
    gate.release();
    opens(&done, 1);
    let (silent, _) = stayed_silent(&mut audio, panicked);
    assert!(silent, "the sound started after the panic");
    assert_eq!(sounds(&mut mix), 0);
}

#[test]
#[ignore = "a panic fades the run out over a second, and a device whose file opens within it still joins"]
fn panic_while_the_second_device_opens_does_not_start_it() {
    let (gate, done) = (Gate::default(), Arc::new(AtomicUsize::new(0)));
    let (mut audio, workspace, _mix_a, mut mix_b, _directory) = on_a_and_b(&gate, &done);
    gate.close();
    let workspace = (0..3).fold(workspace, |workspace, _| audio.sync(workspace, READY_AHEAD));
    let panicked = workspace.apply(Command::Panic).apply(Command::Tick(0.25));
    let panicked = audio.sync(panicked, READY_AHEAD);
    gate.release();
    opens(&done, 1);
    let mut workspace = panicked;
    let joined = !waiting::quiet_for(QUIET, || {
        workspace = audio.sync(std::mem::take(&mut workspace), READY_AHEAD);
        audio.voices[&CueId(1)].keys().len() == 2
    });
    assert!(!joined, "the second device started after the panic");
    assert_eq!(sounds(&mut mix_b), 0);
}

#[test]
fn panic_that_finishes_before_the_file_opens_starts_no_sound() {
    let (_directory, workspace) = fired_promising(audio(), 2.0, 2.0);
    let (gate, done) = (Gate::closed(), Arc::new(AtomicUsize::new(0)));
    let (mut audio, mut mix) = hung(&gate, &done, &workspace);
    let workspace = audio.sync(workspace, READY_AHEAD);
    let faded = workspace.apply(Command::Panic).apply(Command::Tick(1.5));
    let faded = audio.sync(faded, READY_AHEAD);
    assert!(faded.active_of(CueId(1)).is_none(), "the panic is over");
    gate.release();
    opens(&done, 1);
    let (silent, _) = stayed_silent(&mut audio, faded);
    assert!(silent);
    assert_eq!(sounds(&mut mix), 0);
}

#[test]
fn a_second_go_of_the_cue_while_the_file_opens_plays_one_sound() {
    let (_directory, workspace) = fired_promising(audio(), 2.0, 2.0);
    let (gate, done) = (Gate::closed(), Arc::new(AtomicUsize::new(0)));
    let (mut audio, mut mix) = hung(&gate, &done, &workspace);
    let workspace = audio.sync(workspace, READY_AHEAD);
    let again = workspace
        .apply(Command::Standby {
            list: 0,
            cue: Some(CueId(1)),
        })
        .apply(GO);
    let again = audio.sync(again, READY_AHEAD);
    assert_eq!(cues(&audio), [0_u32; 0]);
    gate.release();
    opens(&done, 2);
    let playing = until_playing(&mut audio, again, 1);
    let (_, _) = stayed_silent(&mut audio, playing);
    assert_eq!(sounds(&mut mix), 1, "one run, one sound");
}

#[test]
fn a_second_go_after_the_first_run_began_to_sound_replaces_its_sound() {
    let (_directory, workspace) = fired_promising(audio(), 2.0, 2.0);
    let (gate, done) = (Gate::default(), Arc::new(AtomicUsize::new(0)));
    let (mut audio, mut mix) = hung(&gate, &done, &workspace);
    let workspace = until_playing(&mut audio, workspace, 1);
    assert_eq!(sounds(&mut mix), 1);
    gate.close();
    let again = workspace
        .apply(Command::Standby {
            list: 0,
            cue: Some(CueId(1)),
        })
        .apply(GO);
    let again = audio.sync(again, READY_AHEAD);
    assert_eq!(cues(&audio), [0_u32; 0], "the old sound ends at once");
    assert_eq!(sounds(&mut mix), 0);
    gate.release();
    until_playing(&mut audio, again, 1);
    assert_eq!(sounds(&mut mix), 1);
}

#[test]
fn pause_while_the_file_opens_starts_the_sound_held_until_resumed() {
    let (_directory, workspace) = fired_promising(audio(), 2.0, 2.0);
    let (gate, done) = (Gate::closed(), Arc::new(AtomicUsize::new(0)));
    let (mut audio, mut mix) = hung(&gate, &done, &workspace);
    let workspace = audio.sync(workspace, READY_AHEAD);
    let workspace = audio.sync(workspace.apply(Command::Pause(true)), READY_AHEAD);
    gate.release();
    let workspace = until_playing(&mut audio, workspace, 1);
    assert!(
        held_before(&audio, &mut [&mut mix], 0.05),
        "the sound plays on though the run is paused"
    );
    let mut workspace = audio.sync(workspace.apply(Command::Pause(false)), READY_AHEAD);
    waiting::until("the sound playing on after the resume", || {
        mix.render(&mut [0.0_f32; 800]);
        workspace = audio.sync(std::mem::take(&mut workspace), READY_AHEAD);
        audio.voices[&CueId(1)]
            .position()
            .filter(|place| *place > 0.1)
    });
}

#[test]
fn pause_while_the_second_device_opens_joins_it_held_until_resumed() {
    let (gate, done) = (Gate::default(), Arc::new(AtomicUsize::new(0)));
    let (mut audio, workspace, mut mix_a, mut mix_b, _directory) = on_a_and_b(&gate, &done);
    gate.close();
    let workspace = (0..3).fold(workspace, |workspace, _| audio.sync(workspace, READY_AHEAD));
    let workspace = audio.sync(workspace.apply(Command::Pause(true)), READY_AHEAD);
    gate.release();
    let workspace = until_playing(&mut audio, workspace, 2);
    assert!(
        held_before(&audio, &mut [&mut mix_a, &mut mix_b], 0.05),
        "a sound plays on though the run is paused"
    );
    let mut workspace = audio.sync(workspace.apply(Command::Pause(false)), READY_AHEAD);
    let at = waiting::until("both sounds playing on after the resume", || {
        mix_a.render(&mut [0.0_f32; 800]);
        mix_b.render(&mut [0.0_f32; 800]);
        workspace = audio.sync(std::mem::take(&mut workspace), READY_AHEAD);
        Some(audio.voices[&CueId(1)].positions()).filter(|at| at.iter().all(|place| *place > 0.1))
    });
    assert!((at[0] - at[1]).abs() < 0.05, "{at:?}");
}

#[test]
fn a_file_that_opens_after_its_cue_has_ended_starts_no_sound() {
    let (_directory, workspace) = fired_promising(audio(), 0.5, 0.5);
    let (gate, done) = (Gate::closed(), Arc::new(AtomicUsize::new(0)));
    let (mut audio, mut mix) = hung(&gate, &done, &workspace);
    let workspace = audio.sync(workspace, READY_AHEAD);
    let ended = audio.sync(workspace.apply(Command::Tick(20.0)), READY_AHEAD);
    assert!(
        ended.active_of(CueId(1)).is_none(),
        "the clock ends a run whose sound has not started"
    );
    assert!(!audio.preloader.hurrying());
    gate.release();
    opens(&done, 1);
    let (silent, _) = stayed_silent(&mut audio, ended);
    assert!(silent);
    assert_eq!(sounds(&mut mix), 0);
}

#[test]
fn the_show_closing_while_the_file_opens_starts_no_sound_and_the_next_show_plays_its_own() {
    let (_first, first) = fired_promising(audio(), 2.0, 2.0);
    let (_second, second) = fired_promising(audio(), 1.0, 1.0);
    let (gate, done) = (Gate::closed(), Arc::new(AtomicUsize::new(0)));
    let opens_begun = Arc::new(AtomicUsize::new(0));
    let (held, counted, begun) = (gate.clone(), Arc::clone(&done), Arc::clone(&opens_begun));
    // Only the first open, which is the first show's, hangs
    let (mut audio, mut mix) = with(
        move |wanted| {
            if begun.fetch_add(1, Ordering::SeqCst) == 0 {
                held.pass();
            }
            let made = opened(wanted);
            counted.fetch_add(1, Ordering::SeqCst);
            made
        },
        &first,
    );
    audio.sync(first, READY_AHEAD);
    audio.sync(Workspace::default(), READY_AHEAD);
    // The second show fires its cue, which has the same identity and run
    let second = until_playing(&mut audio, second, 1);
    assert_eq!(sounds(&mut mix), 1);
    gate.release();
    opens(&done, 2);
    let (_, _) = stayed_silent(&mut audio, second);
    assert_eq!(
        sounds(&mut mix),
        1,
        "the sound of the first show is not added"
    );
}

/// Returns whether the sound of a looping cue, whose file opens after the
/// clock has played a second of the run, still loops, where a devamp cue has
/// or has not let it go on before
fn loops_after_hang(devamped: bool) -> bool {
    let (_directory, workspace) = vamp(8000, 2.5, (0.5, 1.5), 0.0);
    let (gate, done) = (Gate::closed(), Arc::new(AtomicUsize::new(0)));
    let (mut audio, _mix) = hung(&gate, &done, &workspace);
    let workspace = audio.sync(workspace, READY_AHEAD);
    let workspace = if devamped {
        workspace.apply(GO)
    } else {
        workspace
    };
    let workspace = audio.sync(workspace.apply(Command::Tick(1.0)), READY_AHEAD);
    gate.release();
    until_playing(&mut audio, workspace, 1);
    audio.voices[&CueId(1)].looped()
}

#[test]
fn a_loop_whose_devamp_came_while_the_file_opened_does_not_loop_once_it_sounds() {
    assert!(loops_after_hang(false), "the control loops");
    assert!(!loops_after_hang(true));
}
