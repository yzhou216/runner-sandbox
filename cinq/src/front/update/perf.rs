// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Throwaway timings of the subscription of a large show

use std::{
    hash::{DefaultHasher, Hash, Hasher},
    hint::black_box,
    time::{Duration, Instant},
};

use crate::{
    back::{Cue, CueId, Kind, Watch, Workspace},
    front::fixtures::app_of,
    testing::{fresh, loaded, sound},
};

fn best(rounds: u32, mut work: impl FnMut() -> Duration) -> Duration {
    (0..rounds).map(|_| work()).min().unwrap_or_default()
}

fn loaded_show(count: u32) -> Workspace {
    let cues = (1..=count)
        .map(|id| {
            Cue::new(CueId(id), id.to_string(), Kind::Audio, format!("Sound {id}"))
                .file(format!("sound{id}.wav"))
                .build()
        })
        .collect();
    (1..=count).fold(fresh(cues), |at, id| {
        at.apply(loaded(id, &format!("sound{id}.wav"), sound(600.0)))
    })
}

#[test]
#[ignore = "timing"]
fn perf_subscription_of_a_large_idle_show() {
    let report: String = [1_000, 5_000]
        .into_iter()
        .map(|count| {
            let idle = loaded_show(count);
            let app = app_of(idle.clone());
            let subscription = best(5, || {
                let began = Instant::now();
                black_box(app.subscription());
                began.elapsed()
            });
            let listing = best(5, || {
                let began = Instant::now();
                let files = Watch::all(&idle, idle.to_recheck());
                let mut hasher = DefaultHasher::new();
                files.hash(&mut hasher);
                black_box(hasher.finish());
                began.elapsed()
            });
            format!(
                "PERF subscription {count} idle cues (base): subscription {subscription:?}, \
                 list and hash of the files {listing:?}\n"
            )
        })
        .collect();
    eprintln!("\n{report}");
}
