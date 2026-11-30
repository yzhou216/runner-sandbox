//! Throwaway fuzzing of the track readers of MP4 files, sandbox only

use super::movie::movie_bytes;
use crate::{
    back::video::track::{self, Track},
    fuzz,
};

fn seeds() -> Vec<Vec<u8>> {
    let plain = [(1, 1), (5, 2), (12, 100), (20, 8), (25, 8)]
        .map(|(count, sync)| movie_bytes(count, sync, &[]))
        .to_vec();
    let sound = movie_bytes(5, 2, &[])
        .windows(4)
        .position(|window| window == b"vide")
        .map(|at| {
            let mut bytes = movie_bytes(5, 2, &[]);
            bytes[at..at + 4].copy_from_slice(b"soun");
            bytes
        });
    plain.into_iter().chain(sound).collect()
}

#[test]
#[ignore]
fn fuzz_track() {
    fuzz::run("track", seeds(), false, |bytes| {
        let path = fuzz::saved(bytes, "mp4");
        let _ = track::probe(&path);
        if let Ok(mut opened) = Track::open(&path) {
            (0..opened.samples.len().min(8)).for_each(|index| {
                if let Ok(sample) = opened.sample(index) {
                    let _ = opened.units(&sample);
                }
            });
            let _ = opened.span(0.0, 1.0);
            let _ = opened.parameter_sets();
        }
    });
}
