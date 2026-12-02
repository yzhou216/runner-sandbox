// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Sandbox-only proof that the picture starts where ffmpeg starts it

use std::{env, path::Path};

use super::Track;

#[test]
fn proof_picture() {
    let (Ok(path), Ok(truth)) = (env::var("PROOF_FILE"), env::var("PROOF_PICTURE_POS")) else {
        return;
    };
    let truth: u64 = truth.trim().parse().expect("a byte offset");
    let track = Track::open(Path::new(&path)).expect("the video opens");
    let (_, _, first) = track.span(0.0, 1.0).expect("the picture has a start");
    let at = |index: usize| track.samples[index].shows;
    let shown = track
        .samples
        .iter()
        .position(|sample| sample.shows == first)
        .expect("a sample shows first");
    let earliest = (0..track.samples.len())
        .min_by(|&a, &b| at(a).total_cmp(&at(b)))
        .expect("samples");
    let wanted = track
        .places
        .iter()
        .position(|place| place.offset == truth)
        .expect("ffmpeg's first picture is a sample");
    println!(
        "PROOF picture file={path} samples={} after_sample={shown} before_sample={earliest} \
         ffmpeg_sample={wanted} after_error={:+.6}s before_error={:+.6}s duration={:.6}s",
        track.samples.len(),
        at(shown) - at(wanted),
        at(earliest) - at(wanted),
        track.duration,
    );
}
