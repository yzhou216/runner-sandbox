// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Sandbox-only proof that the sound starts where ffmpeg starts it

use std::{env, fs, path::Path};

use super::edit::opened;

const RATE: f64 = 44100.0;

fn floats(path: &str) -> Vec<f32> {
    fs::read(path)
        .expect("the raw sound reads")
        .chunks_exact(4)
        .map(|bytes| f32::from_le_bytes(bytes.try_into().expect("four bytes")))
        .collect()
}

#[test]
fn proof_sound() {
    let (Ok(path), Ok(with), Ok(without)) = (
        env::var("PROOF_FILE"),
        env::var("PROOF_WITH"),
        env::var("PROOF_WITHOUT"),
    ) else {
        return;
    };
    let (with, without) = (floats(&with), floats(&without));
    let window = &with[..256];
    let skipped = (0..without.len() - 256)
        .find(|&at| &without[at..at + 256] == window)
        .expect("ffmpeg's first sound is in the whole decode");
    let slice = opened(Path::new(&path)).expect("the sound opens").slice;
    let (from, to) = slice.unwrap_or((0, without.len()));
    println!(
        "PROOF sound file={path} slice={from}..{to} ffmpeg_skips={skipped} ffmpeg_frames={} \
         after_error={:+.6}s before_error={:+.6}s",
        with.len(),
        (from as f64 - skipped as f64) / RATE,
        (0.0 - skipped as f64) / RATE,
    );
}
