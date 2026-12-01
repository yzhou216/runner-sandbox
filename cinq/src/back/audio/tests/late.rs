// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! The sound of a device that joins a run late: where it lands, whether it
//! is paused and at what level, and what the files and threads that open it
//! leave behind

use std::{fs, path::Path};

use tempfile::TempDir;

use super::{
    ask_on, collecting,
    fakes::{Fake, Gate, MAIN, SUB, named},
    going::wanted,
    joining::gated,
    routing::{on_both, readied, sent_to, started},
    saved, silence,
    voice::audio,
};
use crate::{
    back::{
        Audio, Command, Cue, CueId, Edit, OutputEdit, READY_AHEAD, Workspace,
        audio::sound::{
            mixer::{Mix, Mixer},
            opener::Opener,
            preload::{Preloader, opened},
        },
        workspace::tests::{GO, fresh, loaded, sound},
    },
    waiting,
};

/// Syncs `audio` three times with `workspace`, which lets a thread that has
/// been started get going, and returns the workspace
fn synced(audio: &mut Audio, workspace: Workspace) -> Workspace {
    (0..3).fold(workspace, |workspace, _| audio.sync(workspace, READY_AHEAD))
}

/// Renders `frames` frames of two channels from `mix`
fn render(mix: &mut Mix, frames: usize) {
    mix.render(&mut vec![0.0_f32; frames * 2]);
}

/// Renders `frames` frames from `mix` and returns the loudest sample
fn peak(mix: &mut Mix, frames: usize) -> f32 {
    let mut out = vec![0.0_f32; frames * 2];
    mix.render(&mut out);
    out.iter()
        .fold(0.0, |loudest, sample| sample.abs().max(loudest))
}

/// Returns `seconds` of a constant sound as a mono WAV file
fn loud(seconds: f32) -> Vec<u8> {
    let silent = silence(seconds);
    let (header, data) = silent.split_at(44);
    header
        .iter()
        .copied()
        .chain(data.chunks(2).flat_map(|_| 8192_i16.to_le_bytes()))
        .collect()
}

/// Returns audio on the devices `a` and `b`, as [`on_both`] has it, for the
/// show in which GO has fired `cue`, which plays the file of two seconds
/// in `directory`, and the mixes of the devices
fn two_devices(cue: Cue, bytes: &[u8]) -> (Audio, Workspace, Mix, Mix, TempDir) {
    let (directory, _) = saved("silence.wav", bytes);
    let workspace = fresh(vec![cue])
        .directory(directory.path())
        .apply(loaded(1, "silence.wav", sound(2.0)))
        .apply(GO)
        .apply(Command::EditOutput(MAIN, OutputEdit::Device(named("a"))))
        .apply(Command::add_output(1, 1))
        .apply(Command::EditOutput(SUB, OutputEdit::Device(named("b"))));
    let mut audio = Audio::open(None);
    audio.opener = Opener::with(Fake::default());
    let (a, mix_a) = Mixer::bench(2, 2, 8000, 16);
    let (b, mix_b) = Mixer::bench(2, 2, 8000, 16);
    audio.mixers.insert(Some("a".to_owned()), Ok(a));
    audio.mixers.insert(Some("b".to_owned()), Ok(b));
    (
        audio,
        sent_to(workspace, &[MAIN, SUB]),
        mix_a,
        mix_b,
        directory,
    )
}

/// Makes the files of the sounds of `audio` open once `gate` lets them, and
/// makes the sound of cue 1 ready on the device `a`
fn hung(audio: &mut Audio, workspace: &Workspace, gate: &Gate) {
    let gate = gate.clone();
    audio.preloader = Preloader::with(move |wanted| {
        gate.pass();
        opened(wanted)
    });
    audio.preloader.want(vec![ask_on(&wanted(workspace), "a")]);
    collecting(&mut audio.preloader, |preloader| preloader.ready(CueId(1)))
        .expect("the sound is made ready");
}

#[test]
fn a_device_that_joins_a_paused_run_stays_where_the_others_are_paused() {
    let gate = Gate::default();
    let (mut audio, workspace, mut mix_a, mut mix_b, _directory) = gated(&gate);
    gate.close();
    let workspace = synced(&mut audio, workspace);
    render(&mut mix_a, 400);
    let workspace = synced(&mut audio, workspace.apply(Command::Pause(true)));
    render(&mut mix_a, 400);
    let before = audio.voices[&CueId(1)].positions();
    gate.release();
    waiting::until("the sound joining", || {
        audio.sync(workspace.clone(), READY_AHEAD);
        (audio.voices[&CueId(1)].keys().len() == 2).then_some(())
    });
    render(&mut mix_a, 800);
    render(&mut mix_b, 800);
    let at = audio.voices[&CueId(1)].positions();
    assert!(
        (at[1] - at[0]).abs() < 0.005,
        "the paused sound that joined sits where the others do: {before:?} then {at:?}"
    );
    assert!(
        (at[0] - before[0]).abs() < 1e-6,
        "the others stay paused: {before:?} then {at:?}"
    );
}

#[test]
fn a_device_that_joins_after_a_pass_of_the_loop_lands_in_step() {
    let cue = Cue {
        looping: true,
        loop_start: 0.1_f32.into(),
        loop_end: 0.3_f32.into(),
        ..audio()
    };
    let gate = Gate::default();
    let (mut audio, workspace, mut mix_a, _mix_b, _directory) = two_devices(cue, &silence(2.0));
    hung(&mut audio, &workspace, &gate);
    gate.close();
    let workspace = synced(&mut audio, workspace);
    assert_eq!(audio.voices[&CueId(1)].keys().len(), 1);
    // The run plays on through several passes of its loop
    let mut workspace = workspace;
    waiting::until("the run passing the loop", || {
        render(&mut mix_a, 80);
        workspace = audio.sync(
            std::mem::take(&mut workspace).apply(Command::Tick(0.01)),
            READY_AHEAD,
        );
        workspace
            .active_of(CueId(1))
            .is_some_and(|active| active.played() > 0.7)
            .then_some(())
    });
    gate.release();
    waiting::until("the sound joining", || {
        audio.sync(workspace.clone(), READY_AHEAD);
        (audio.voices[&CueId(1)].keys().len() == 2).then_some(())
    });
    let at = audio.voices[&CueId(1)].positions();
    assert!(
        (at[1] - at[0]).abs() < 0.05 && at.iter().all(|place| (0.09..=0.32).contains(place)),
        "both sit in the loop at one place: {at:?}"
    );
}

#[test]
fn a_device_that_joins_after_a_change_of_level_plays_at_the_new_level() {
    let gate = Gate::default();
    let (mut audio, workspace, mut mix_a, mut mix_b, _directory) = two_devices(audio(), &loud(2.0));
    hung(&mut audio, &workspace, &gate);
    gate.close();
    let workspace = synced(&mut audio, workspace);
    let workspace = synced(
        &mut audio,
        workspace.apply(Command::Edit(CueId(1), Edit::Level(-12.0))),
    );
    // The level has glided by now
    render(&mut mix_a, 2000);
    gate.release();
    waiting::until("the sound joining", || {
        audio.sync(workspace.clone(), READY_AHEAD);
        (audio.voices[&CueId(1)].keys().len() == 2).then_some(())
    });
    // A decoder that runs behind the mix leaves a moment of silence
    let (first, second) = waiting::until("both sounds heard", || {
        let (first, second) = (peak(&mut mix_a, 80), peak(&mut mix_b, 80));
        (first > 0.0 && second > 0.0).then_some((first, second))
    });
    assert!(
        (second / first - 1.0).abs() < 0.1,
        "the first plays at {first} and the joined sound at {second}"
    );
}

/// Returns how many descriptors of this process hold the file at `path`
fn holding(path: &Path) -> usize {
    fs::read_dir("/proc/self/fd").map_or(0, |entries| {
        entries
            .filter_map(Result::ok)
            .filter(|entry| fs::read_link(entry.path()).is_ok_and(|target| target == path))
            .count()
    })
}

/// Syncs `audio` and renders its mixes until nothing holds the file at
/// `path` open any more
fn released(audio: &mut Audio, workspace: &Workspace, mixes: [&mut Mix; 2], path: &Path) {
    let [first, second] = mixes;
    waiting::until("the files closing", || {
        render(first, 80);
        render(second, 80);
        audio.sync(workspace.clone(), READY_AHEAD);
        (holding(path) == 0).then_some(())
    });
}

#[cfg(target_os = "linux")]
#[test]
fn many_gos_made_ready_ahead_leave_no_file_open_once_the_cue_has_stopped() {
    let (mut audio, workspace, mut mix_a, mut mix_b, directory) = on_both();
    let path = directory.path().join("silence.wav");
    let workspace = started(&mut audio, workspace, 2);
    // The mixes render in between, as devices do, so that their rings of
    // commands do not fill
    let workspace = (0..15).fold(workspace, |workspace, _| {
        render(&mut mix_a, 400);
        render(&mut mix_b, 400);
        let ready = readied(&mut audio, workspace);
        audio.sync(ready.apply(GO), READY_AHEAD)
    });
    let stopped = audio.sync(workspace.apply(Command::Stop(CueId(1))), READY_AHEAD);
    released(&mut audio, &stopped, [&mut mix_a, &mut mix_b], &path);
    assert!(audio.voices.is_empty());
    assert!(!audio.preloader.hurrying());
}

#[cfg(target_os = "linux")]
#[test]
fn many_gos_that_wait_on_a_hung_drive_leave_no_thread_or_file_behind_once_it_wakes() {
    let gate = Gate::default();
    let (mut audio, workspace, mut mix_a, mut mix_b, directory) = on_both();
    let path = directory.path().join("silence.wav");
    let hang = gate.clone();
    audio.preloader = Preloader::with(move |wanted| {
        hang.pass();
        opened(wanted)
    });
    gate.close();
    let workspace = (0..8).fold(workspace, |workspace, _| {
        let fired = synced(&mut audio, workspace);
        assert!(audio.preloader.hurrying(), "the files are opening");
        let stopped = audio.sync(fired.apply(Command::Stop(CueId(1))), READY_AHEAD);
        assert!(
            !audio.preloader.hurrying(),
            "a stopped run is not waited for"
        );
        stopped
            .apply(Command::Standby {
                list: 0,
                cue: Some(CueId(1)),
            })
            .apply(GO)
    });
    let stopped = audio.sync(workspace.apply(Command::Stop(CueId(1))), READY_AHEAD);
    gate.release();
    released(&mut audio, &stopped, [&mut mix_a, &mut mix_b], &path);
    assert!(audio.voices.is_empty());
    assert!(!audio.preloader.hurrying());
    assert_eq!(audio.checks(), None);
}
