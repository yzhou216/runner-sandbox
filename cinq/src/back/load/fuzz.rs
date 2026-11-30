//! Throwaway fuzzing of the loader of files, which survives panics, sandbox only

use std::fs;

use super::probe;
use crate::{
    back::{
        Kind,
        audio::tests::{silence, silence_at, silence_in},
        video::tests::movie::movie,
    },
    fuzz,
};

fn run(name: &'static str, kind: Kind, extension: &'static str, seeds: Vec<Vec<u8>>) {
    fuzz::run(name, seeds, false, move |bytes| {
        let path = fuzz::saved(bytes, extension);
        let _ = probe(&(path, kind));
    });
}

#[test]
#[ignore]
fn fuzz_sound() {
    let seeds = vec![
        silence(0.1),
        silence_at(0.1, 0),
        silence_in(0.1, 8000, 2),
        silence_in(0.1, 8000, 6),
        silence_in(0.5, 44100, 1),
    ];
    run("probe", Kind::Audio, "wav", seeds);
}

#[test]
#[ignore]
fn fuzz_video() {
    let seeds = [(1, 1), (5, 2), (20, 8)]
        .map(|(count, sync)| {
            let (_directory, path) = movie(count, sync);
            fs::read(path).expect("the video reads")
        })
        .to_vec();
    run("probe_video", Kind::Video, "mp4", seeds);
}
