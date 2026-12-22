// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Throwaway timings of loads and of the undo history on a large show

use std::{
    hint::black_box,
    time::{Duration, Instant},
};

use super::*;
use crate::{back::Change, testing::found};

fn best(rounds: u32, mut work: impl FnMut() -> Duration) -> Duration {
    (0..rounds).map(|_| work()).min().unwrap_or_default()
}

/// Returns the time that `work` takes on `start`, leaving out the drop of
/// what it returns
fn timed(start: Workspace, work: impl FnOnce(Workspace) -> Workspace) -> Duration {
    let began = Instant::now();
    let done = work(start);
    let took = began.elapsed();
    drop(black_box(done));
    took
}

/// Returns `count` audio cues, each of a file of its own, none loaded
fn unloaded(count: u32) -> Workspace {
    fresh(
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
    )
}

fn loads(count: u32) -> Vec<Command> {
    (1..=count)
        .map(|id| loaded(id, &format!("sound{id}.wav"), sound(600.0)))
        .collect()
}

#[test]
#[ignore = "timing"]
fn perf_loads_applied_one_at_a_time() {
    let report: String = [2_500, 5_000, 10_000]
        .into_iter()
        .map(|count| {
            let took = best(3, || {
                let (start, commands) = (unloaded(count), loads(count));
                let began = Instant::now();
                let done = commands.into_iter().fold(start, Workspace::apply);
                let took = began.elapsed();
                assert_eq!(done.unloaded().count(), 0);
                took
            });
            let together = best(3, || {
                let start = unloaded(count);
                let found = (1..=count)
                    .map(|id| found(id, &format!("sound{id}.wav"), sound(600.0)))
                    .collect();
                let began = Instant::now();
                let done = start.apply(Command::Loaded(found));
                let took = began.elapsed();
                assert_eq!(done.unloaded().count(), 0);
                took
            });
            eprintln!("PERF loads {count}: {together:?} for every load as one command");
            let all = unloaded(count);
            let edit = best(5, || {
                timed(all.clone(), |at| at.apply(rename(count / 2, "Renamed")))
            });
            format!(
                "PERF loads {count}: {took:?} for every load, {:?} each; one rename {edit:?}\n",
                took / count,
            )
        })
        .collect();
    eprintln!("\n{report}");
}

fn kept(change: Option<&Change>) -> usize {
    match change {
        Some(Change::Regrouped { before, after, .. }) => {
            (before.len() + after.len()) * std::mem::size_of::<(CueId, u8)>()
        }
        _ => 0,
    }
}

#[test]
#[ignore = "timing"]
fn perf_undo_history_growth() {
    let plain = workspace((1..=5_000).map(audio).collect());
    // Renames of two cues in turn, which join into no change of one
    let (renamed, times) =
        (0..20_000_u32).fold((plain.clone(), Vec::new()), |(at, times), index| {
            let began = Instant::now();
            let next = at.apply(rename(1 + index % 2, &format!("Name {index}")));
            let took = began.elapsed();
            (next, times.into_iter().chain([took]).collect::<Vec<_>>())
        });
    let chunk = |range: std::ops::Range<usize>| -> Duration {
        times[range.clone()].iter().sum::<Duration>() / u32::try_from(range.len()).unwrap()
    };
    let undo = best(5, || timed(renamed.clone(), |at| at.apply(Command::Undo)));
    let redo = {
        let undone = renamed.clone().apply(Command::Undo);
        best(5, || timed(undone.clone(), |at| at.apply(Command::Redo)))
    };
    // Indents and outdents of one cue in turn, each recording the order and
    // depths of the list before and after
    let grouped = plain.apply(Command::Add {
        list: 0,
        kind: Kind::Group,
        at: Place::Before(CueId(1)),
        count: 1,
    });
    let second = grouped.lists()[0].cues[1].id;
    let began = Instant::now();
    let regrouped = (0..1_000).fold(grouped, |at, index| {
        at.apply(if index % 2 == 0 {
            Command::Indent(vec![second])
        } else {
            Command::Outdent(vec![second])
        })
    });
    let per_indent = began.elapsed() / 1_000;
    let top = kept(regrouped.undoable());
    let undone = regrouped.clone().apply(Command::Undo);
    let below = kept(undone.undoable());
    let moved_away = kept(undone.redoable());
    let regroup_undo = best(5, || {
        timed(regrouped.clone(), |at| {
            at.apply(Command::Undo).apply(Command::Undo)
        })
    }) / 2;
    eprintln!(
        "\nPERF undo: rename at depth 0-1k {:?}, 9-10k {:?}, 19-20k {:?}, \
         undo at 20k {undo:?}, redo at 20k {redo:?}, {} bytes a change\n\
         PERF regroup: {per_indent:?} per indent of 5000 cues, undo {regroup_undo:?}, \
         bytes kept by the newest {top}, by one below it {below}, by one undone {moved_away}\n\
         PERF sizes: Change {} bytes, Cue {} bytes\n",
        chunk(0..1_000),
        chunk(9_000..10_000),
        chunk(19_000..20_000),
        std::mem::size_of::<Change>() + std::mem::size_of::<u64>(),
        std::mem::size_of::<Change>(),
        std::mem::size_of::<Cue>(),
    );
}
