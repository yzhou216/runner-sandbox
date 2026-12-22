// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Throwaway timings of a search of a large show

use std::{
    hint::black_box,
    time::{Duration, Instant},
};

use super::matching::{found, matching};
use crate::{
    back::{Cue, CueId, Kind},
    front::{Direction, fixtures::app_of},
    testing::fresh,
};

fn best(rounds: u32, mut work: impl FnMut() -> Duration) -> Duration {
    (0..rounds).map(|_| work()).min().unwrap_or_default()
}

#[test]
#[ignore = "timing"]
fn perf_search_of_a_large_show() {
    let report: String = [1_000, 5_000, 10_000]
        .into_iter()
        .map(|count| {
            let app = app_of(fresh(
                (1..=count)
                    .map(|id| {
                        Cue::new(
                            CueId(id),
                            id.to_string(),
                            Kind::Audio,
                            format!("Thunder roll number {id} stage left"),
                        )
                        .file(format!("sounds/thunder {id}.wav"))
                        .build()
                    })
                    .collect(),
            ));
            let texts = best(3, || {
                let began = Instant::now();
                black_box(app.row_texts());
                began.elapsed()
            });
            let rows = app.row_texts();
            let typed = best(3, || {
                let began = Instant::now();
                black_box(found(
                    &app.row_texts(),
                    "rainfall",
                    Some(0),
                    Direction::Forward,
                ));
                began.elapsed()
            });
            let fold_only = best(3, || {
                let began = Instant::now();
                black_box(found(&rows, "rainfall", Some(0), Direction::Forward));
                began.elapsed()
            });
            let counted = best(3, || {
                let began = Instant::now();
                black_box(matching(&rows, "thunder"));
                began.elapsed()
            });
            format!(
                "PERF search {count}: row texts {texts:?}, keystroke without a match {typed:?} \
                 (of which matching {fold_only:?}), count of matches {counted:?}\n"
            )
        })
        .collect();
    eprintln!("\n{report}");
}
