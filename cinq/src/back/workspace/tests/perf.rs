// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Throwaway timings of the workspace on a large show

use std::{
    hint::black_box,
    path::Path,
    time::{Duration, Instant},
};

use super::*;

fn best(rounds: u32, mut work: impl FnMut() -> Duration) -> Duration {
    (0..rounds).map(|_| work()).min().unwrap_or_default()
}

/// Returns `count` audio cues that each continue to the next, the last one
/// plain, loaded as ten seconds of sound
fn chain(count: u32) -> Workspace {
    workspace(
        (1..=count)
            .map(|id| {
                if id < count {
                    continuing(id)
                } else {
                    audio(id)
                }
            })
            .collect(),
    )
}

#[test]
#[ignore = "timing"]
fn perf_heard_and_tick_in_a_running_chain() {
    let report: String = [1_000, 2_500, 5_000]
        .into_iter()
        .map(|count| {
            let fired = chain(count).apply(GO);
            let run = fired.active_of(CueId(1)).expect("cue 1 runs").run;
            let following = fired
                .active()
                .iter()
                .filter(|active| active.after.is_some())
                .count();
            let heard = best(5, || {
                let start = fired.clone();
                let began = Instant::now();
                black_box(start.apply(Command::Heard {
                    cue: CueId(1),
                    run,
                    played: 0.01,
                }));
                began.elapsed()
            });
            let tick = best(5, || {
                let start = fired.clone();
                let began = Instant::now();
                black_box(start.apply(Command::Tick(0.03)));
                began.elapsed()
            });
            let clone = best(5, || {
                let began = Instant::now();
                black_box(fired.clone());
                began.elapsed()
            });
            format!(
                "PERF chain {count}: {} active, {following} followers, heard {heard:?}, \
                 tick {tick:?}, clone {clone:?}\n",
                fired.active().len()
            )
        })
        .collect();
    eprintln!("\n{report}");
}

#[test]
#[ignore = "timing"]
fn perf_loads_applied_one_at_a_time() {
    let report: String = [2_500, 5_000, 10_000]
        .into_iter()
        .map(|count| {
            let cues: Vec<Cue> = (1..=count).map(audio).collect();
            let began = Instant::now();
            let loaded = workspace(cues);
            let took = began.elapsed();
            format!(
                "PERF loads {count}: {took:?} for every load, {:?} each\n",
                took / count,
            ) + &format!("  (loaded {})\n", loaded.unloaded().count())
        })
        .collect();
    eprintln!("\n{report}");
}

#[test]
#[ignore = "timing"]
fn perf_open_and_save_a_large_show() {
    let report: String = [5_000, 20_000]
        .into_iter()
        .map(|count| {
            let show = chain(count);
            let directory = Path::new("/show");
            let text = show.show(Some(directory));
            let save = best(3, || {
                let began = Instant::now();
                black_box(show.show(Some(directory)));
                began.elapsed()
            });
            let draft = best(3, || {
                let began = Instant::now();
                black_box(show.draft());
                began.elapsed()
            });
            let open = best(3, || {
                let began = Instant::now();
                black_box(Workspace::from_show(&text, directory).expect("opens"));
                began.elapsed()
            });
            format!(
                "PERF show {count}: {} bytes, save {save:?}, draft {draft:?}, open {open:?}\n",
                text.len()
            )
        })
        .collect();
    eprintln!("\n{report}");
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
    let undo = best(3, || {
        let start = renamed.clone();
        let began = Instant::now();
        black_box(start.apply(Command::Undo));
        began.elapsed()
    });
    // Indents and outdents of one cue in turn, each recording the order and
    // depths of the whole list before and after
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
    let entries = regrouped.lists()[0].cues.len();
    eprintln!(
        "\nPERF undo: rename at depth 0-1k {:?}, 9-10k {:?}, 19-20k {:?}, undo at 20k {undo:?}\n\
         PERF regroup: {per_indent:?} per indent of 5000 cues, {} bytes kept per change\n",
        chunk(0..1_000),
        chunk(9_000..10_000),
        chunk(19_000..20_000),
        2 * entries * std::mem::size_of::<(CueId, u8)>(),
    );
}

#[test]
#[ignore = "timing"]
fn perf_per_sync_reach_and_destinations() {
    let plain = workspace((1..=5_000).map(audio).collect());
    let fired = chain(5_000).apply(GO);
    let ahead_plain = best(5, || {
        let began = Instant::now();
        black_box(plain.ahead().len());
        began.elapsed()
    });
    let ahead_fired = best(5, || {
        let began = Instant::now();
        black_box(fired.ahead().len());
        began.elapsed()
    });
    let network = workspace(
        (1..=5_000)
            .map(|id| Cue {
                destination: "10.0.0.5:8000".to_owned(),
                message: "/go".to_owned(),
                ..Cue::new(CueId(id), id.to_string(), Kind::Network, "Desk").build()
            })
            .collect(),
    );
    let destinations = best(5, || {
        let began = Instant::now();
        black_box(network.destinations().len());
        began.elapsed()
    });
    eprintln!(
        "\nPERF sync: ahead of 5000 plain {ahead_plain:?}, ahead of a running chain of 5000 \
         {ahead_fired:?}, destinations of 5000 network cues {destinations:?}\n"
    );
}
