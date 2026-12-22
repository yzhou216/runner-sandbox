// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Throwaway timings of opening a large show through the update loop

use std::time::{Duration, Instant};

use crate::{
    back::{Cue, CueId, Found, Kind},
    front::{App, Message, Report, fixtures::app_of},
    testing::{found as finding, fresh, sound},
};

fn best(rounds: u32, mut work: impl FnMut() -> Duration) -> Duration {
    (0..rounds).map(|_| work()).min().unwrap_or_default()
}

/// Returns an app with `count` audio cues, each of a file of its own,
/// none loaded
fn unloaded(count: u32) -> App {
    app_of(fresh(
        (1..=count)
            .map(|id| {
                Cue::new(
                    CueId(id),
                    id.to_string(),
                    Kind::Audio,
                    format!("Sound {id}"),
                )
                .file(format!("sound{id}.wav"))
                .build()
            })
            .collect(),
    ))
}

/// Returns the payloads of the messages that bring what reading each file
/// found, `each` files to a message
fn found(count: u32, each: usize) -> Vec<Vec<Found>> {
    let all: Vec<Found> = (1..=count)
        .map(|id| finding(id, &format!("sound{id}.wav"), sound(600.0)))
        .collect();
    all.chunks(each).map(<[Found]>::to_vec).collect()
}

/// Returns the time that the update loop takes for the messages
fn opened(count: u32, each: usize) -> Duration {
    best(3, || {
        let (app, messages) = (unloaded(count), found(count, each));
        let show = app.show.id();
        let began = Instant::now();
        let app = messages.into_iter().fold(app, |app, found| {
            app.next(Message::Report(Report::Loaded(show, Some(found))))
                .0
        });
        let took = began.elapsed();
        assert_eq!(app.workspace.unloaded().count(), 0);
        took
    })
}

#[test]
#[ignore = "timing"]
fn perf_open_of_a_large_show() {
    let report: String = [5_000, 10_000]
        .into_iter()
        .map(|count| {
            format!(
                "PERF open {count}: one message for each file {:?}, \
                 4096 files a message {:?}, 64 files a message {:?}\n",
                opened(count, 1),
                opened(count, 4096),
                opened(count, 64),
            )
        })
        .collect();
    eprintln!("\n{report}");
}
