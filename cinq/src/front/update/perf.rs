// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Throwaway timings of the update loop on a large show

use std::{
    hint::black_box,
    time::{Duration, Instant},
};

use crate::{
    back::{Advance, Command, Cue, CueId, Kind, Watch, Workspace},
    front::{App, Message, Report, fixtures::app_of},
    testing::{GO, fresh, loaded, sound},
};

fn best(rounds: u32, mut work: impl FnMut() -> Duration) -> Duration {
    (0..rounds).map(|_| work()).min().unwrap_or_default()
}

/// Returns `count` audio cues, each of a file of its own, which continue
/// to the next where `chained`
fn cues(count: u32, chained: bool) -> Vec<Cue> {
    (1..=count)
        .map(|id| {
            let cue = Cue::new(
                CueId(id),
                id.to_string(),
                Kind::Audio,
                format!("Sound {id}"),
            )
            .file(format!("sound{id}.wav"))
            .build();
            Cue {
                advance: if chained && id < count {
                    Advance::Continue
                } else {
                    cue.advance
                },
                ..cue
            }
        })
        .collect()
}

fn loaded_show(count: u32, chained: bool) -> Workspace {
    (1..=count).fold(fresh(cues(count, chained)), |at, id| {
        at.apply(loaded(id, &format!("sound{id}.wav"), sound(600.0)))
    })
}

#[test]
#[ignore = "timing"]
fn perf_tick_and_subscription_of_a_running_chain() {
    let report: String = [1_000, 5_000]
        .into_iter()
        .map(|count| {
            let idle = loaded_show(count, true);
            let subscription_idle = best(5, || {
                let app = app_of(idle.clone());
                let began = Instant::now();
                black_box(app.subscription());
                began.elapsed()
            });
            let watch_hash = best(5, || {
                use std::hash::{DefaultHasher, Hash, Hasher};
                let began = Instant::now();
                let files = Watch::all(&idle, idle.to_recheck());
                let mut hasher = DefaultHasher::new();
                files.hash(&mut hasher);
                black_box(hasher.finish());
                began.elapsed()
            });
            let fired = idle.apply(GO);
            let tick = best(5, || {
                let app = App {
                    last_tick: Some(Instant::now()),
                    ..app_of(fired.clone())
                };
                let now = Instant::now();
                let began = Instant::now();
                black_box(app.next(Message::Report(Report::Tick(now))));
                began.elapsed()
            });
            let subscription_running = best(5, || {
                let app = app_of(fired.clone());
                let began = Instant::now();
                black_box(app.subscription());
                began.elapsed()
            });
            format!(
                "PERF update {count}: subscription idle {subscription_idle:?}, \
                 watch list and hash {watch_hash:?}, tick message {tick:?}, \
                 subscription running {subscription_running:?} ({} active)\n",
                fired.active().len()
            )
        })
        .collect();
    eprintln!("\n{report}");
}

#[test]
#[ignore = "timing"]
fn perf_one_message_for_each_file_loaded() {
    let report: String = [1_000, 5_000]
        .into_iter()
        .map(|count| {
            let app = app_of(fresh(cues(count, false)));
            let show = app.show.id();
            let found: Vec<Command> = (1..=count)
                .map(|id| loaded(id, &format!("sound{id}.wav"), sound(600.0)))
                .collect();
            let began = Instant::now();
            let app = found.into_iter().fold(app, |app, command| {
                app.next(Message::Report(Report::Loaded(show, Some(vec![command]))))
                    .0
            });
            let took = began.elapsed();
            format!(
                "PERF load messages {count}: {took:?} in all, {:?} each, {} left unloaded\n",
                took / count,
                app.workspace.unloaded().count()
            )
        })
        .collect();
    eprintln!("\n{report}");
}
