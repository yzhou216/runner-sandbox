// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use super::{RAMP, RATE, gains, steady, voice};
use crate::back::audio::sound::mixer::{Mix, Mixer};

/// Returns a mixer whose ring holds one command, which holds the sound that
/// plays on the first channel, and the mix that has yet to take it
fn crowded() -> (Mixer, Mix, u64, impl Sized) {
    let (mut mixer, mix) = Mixer::bench(2, 2, RATE, 1);
    let (renderer, manager) = voice(RATE);
    let id = mixer
        .add(renderer, gains(2, &[(0, [1.0, 0.0])]))
        .expect("the ring takes the sound");
    (mixer, mix, id, manager)
}

/// Renders `frames` frames of `mix` and returns its two channels
fn heard(mix: &mut Mix, frames: usize) -> [Vec<f32>; 2] {
    let mut out = vec![0.0_f32; frames * 2];
    mix.render(&mut out);
    [0, 1].map(|channel| out.iter().skip(channel).step_by(2).copied().collect())
}

#[test]
#[ignore = "a route that finds the ring of commands full is lost without a word"]
fn route_that_finds_the_ring_full_reaches_the_sound_all_the_same() {
    let (mut mixer, mut mix, id, _manager) = crowded();
    mixer.route(id, gains(2, &[(1, [1.0, 0.0])]));
    heard(&mut mix, 256);
    let [first, second] = heard(&mut mix, 2 * RAMP);
    assert!(steady(&second[RAMP..], super::SOUND.left), "it moved over");
    assert!(first.iter().skip(RAMP).all(|sample| sample.abs() < 1e-4));
}

#[test]
#[ignore = "a removal that finds the ring of commands full is lost, and the sound plays on"]
fn removal_that_finds_the_ring_full_still_stops_the_sound() {
    let (mut mixer, mut mix, id, _manager) = crowded();
    mixer.remove(id);
    heard(&mut mix, 256);
    let [first, _] = heard(&mut mix, 2 * RAMP);
    assert!(first[RAMP..].iter().all(|sample| sample.abs() < 1e-4));
    assert_eq!(mix.sounds(), 0, "the sound went");
}
