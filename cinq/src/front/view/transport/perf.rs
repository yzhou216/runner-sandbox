// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Throwaway timings of the transport over a long chain at standby

use std::{
    hint::black_box,
    time::{Duration, Instant},
};

use iced::Size;
use iced_runtime::user_interface::{Cache, UserInterface};

use crate::{
    back::{Advance, Cue, CueId, Kind, Workspace},
    front::{
        App,
        fixtures::app_of,
        view::{view, widget::probe},
    },
    testing::{fresh, loaded, sound},
};

fn best(rounds: u32, mut work: impl FnMut() -> Duration) -> Duration {
    (0..rounds).map(|_| work()).min().unwrap_or_default()
}

/// Returns `count` audio cues whose first `chained` continue to the next,
/// with standby on the first, loaded where `load`
fn chained(count: u32, chained: u32, load: bool) -> Workspace {
    let cues = (1..=count)
        .map(|id| {
            let cue = Cue::new(CueId(id), id.to_string(), Kind::Audio, format!("Bells {id}"))
                .file(format!("sound{id}.wav"))
                .build();
            Cue {
                advance: if id < chained {
                    Advance::Continue
                } else {
                    cue.advance
                },
                ..cue
            }
        })
        .collect();
    if load {
        (1..=count).fold(fresh(cues), |at, id| {
            at.apply(loaded(id, &format!("sound{id}.wav"), sound(600.0)))
        })
    } else {
        fresh(cues)
    }
}

fn frame(app: &App, renderer: &mut iced::Renderer) -> Duration {
    let began = Instant::now();
    let interface =
        UserInterface::build(view(app), Size::new(1920.0, 1080.0), Cache::new(), renderer);
    let took = began.elapsed();
    drop(interface);
    took
}

#[test]
#[ignore = "timing"]
fn perf_transport_chain_at_standby() {
    let mut renderer = probe::renderer();
    let report: String = [
        (5_000, 1, true),
        (5_000, 20, true),
        (5_000, 100, true),
        (5_000, 500, true),
        (5_000, 5_000, true),
        (5_000, 500, false),
        (5_000, 5_000, false),
        (10_000, 10_000, true),
    ]
    .into_iter()
    .map(|(count, length, load)| {
        let app = app_of(chained(count, length, load));
        let transport = best(5, || {
            let began = Instant::now();
            black_box(super::view(&app, 1920.0));
            began.elapsed()
        });
        let next = best(5, || {
            let began = Instant::now();
            black_box(app.workspace.next_go(app.current()).count());
            began.elapsed()
        });
        let _ = frame(&app, &mut renderer);
        let whole = best(5, || frame(&app, &mut renderer));
        format!(
            "PERF transport chain {length} of {count} loaded {load}: transport {transport:?}, \
             next GO count {next:?}, whole frame {whole:?}\n"
        )
    })
    .collect();
    eprintln!("\n{report}");
}
