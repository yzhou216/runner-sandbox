// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Throwaway count of the pictures made ready ahead for a chain

use std::time::Instant;

use super::*;
use crate::{back::Advance, testing::temporary};

#[test]
#[ignore = "timing"]
fn perf_pictures_made_ready_for_a_chain_of_slides() {
    let directory = temporary();
    let path = directory.path().join("slide.png");
    image::RgbaImage::new(1920, 1080)
        .save(&path)
        .expect("written");
    let report: String = [10_u32, 100]
        .into_iter()
        .map(|count| {
            let cues = (1..=count)
                .map(|id| Cue {
                    advance: Advance::Continue,
                    ..Cue::new(CueId(id), id.to_string(), Kind::Picture, "Slide")
                        .file("slide.png")
                        .build()
                })
                .collect();
            let workspace = showing_cues(&path, cues);
            let mut video = Video::default();
            let began = Instant::now();
            let _ = video.sync(workspace);
            let took = began.elapsed();
            format!(
                "PERF slides {count} chained at standby: {} players made ready in {took:?}, \
                 {} MiB of pictures once decoded\n",
                video.ready.len(),
                video.ready.len() * 1920 * 1080 * 4 >> 20
            )
        })
        .collect();
    eprintln!("\n{report}");
}
