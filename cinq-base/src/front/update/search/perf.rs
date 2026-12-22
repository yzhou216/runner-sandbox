// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Throwaway timings of the search line over a large show

use std::time::{Duration, Instant};

use crate::{
    back::{Cue, CueId, Kind},
    front::{App, Direction, fixtures::app_of},
    testing::fresh,
};

fn show(count: u32) -> App {
    app_of(fresh(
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
    ))
}

/// Returns `app` after each of `texts` typed into its search line, with the
/// time that each took
fn typed(app: App, texts: &[&str]) -> (App, Vec<Duration>) {
    texts.iter().fold((app, Vec::new()), |(app, took), text| {
        let began = Instant::now();
        let (app, _) = app.search_typed((*text).to_owned());
        let elapsed = began.elapsed();
        (app, took.into_iter().chain([elapsed]).collect())
    })
}

#[test]
#[ignore = "timing"]
fn perf_transport_search_line() {
    let report: String = [1_000, 5_000, 10_000]
        .into_iter()
        .map(|count| {
            let texts = {
                let app = show(count);
                (0..5)
                    .map(|_| {
                        let began = Instant::now();
                        std::hint::black_box(app.row_texts());
                        began.elapsed()
                    })
                    .min()
                    .unwrap_or_default()
            };
            let app = show(count);
            let began = Instant::now();
            let (app, _) = app.searching(Direction::Forward);
            let opened = began.elapsed();
            let misses = ["r", "ra", "rai", "rain", "rainf", "rainfa", "rainfal", "rainfall"];
            let (app, missed) = typed(app, &misses);
            let (app, _) = typed(app, &[""]);
            let hits = ["t", "th", "thu", "thun", "thund", "thunde", "thunder"];
            let (app, hit) = typed(app, &hits);
            let (app, _) = typed(app, &["thunder roll number 7 "]);
            let (app, _) = app.search_accepted();
            let stepped = (0..5)
                .scan(app, |app, _| {
                    let began = Instant::now();
                    let (next, _) = std::mem::take(app).search_stepped(1);
                    let took = began.elapsed();
                    *app = next;
                    Some(took)
                })
                .collect::<Vec<_>>();
            let best = |took: &[Duration]| took.iter().min().copied().unwrap_or_default();
            let worst = |took: &[Duration]| took.iter().max().copied().unwrap_or_default();
            format!(
                "PERF search line {count}: row texts {texts:?}, open {opened:?}, keystroke without a match best {:?} \
                 worst {:?}, keystroke with matches best {:?} worst {:?}, next match best {:?} \
                 worst {:?}\n",
                best(&missed),
                worst(&missed),
                best(&hit),
                worst(&hit),
                best(&stepped),
                worst(&stepped),
            )
        })
        .collect();
    eprintln!("\n{report}");
}
