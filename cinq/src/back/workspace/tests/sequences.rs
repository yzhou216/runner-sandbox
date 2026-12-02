// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

mod commands;
mod dice;
mod show;

use std::{
    collections::HashSet,
    panic::{AssertUnwindSafe, catch_unwind},
};

use super::*;
use dice::Dice;

fn step(workspace: Workspace, command: &Command, what: &str) -> Workspace {
    catch_unwind(AssertUnwindSafe(|| workspace.apply(command.clone())))
        .unwrap_or_else(|_| panic!("panic in apply, {what}"))
}

fn check(workspace: &Workspace, what: &str) {
    let all: Vec<CueId> = workspace.cues().map(|cue| cue.id).collect();
    let distinct: HashSet<&CueId> = all.iter().collect();
    assert_eq!(
        distinct.len(),
        all.len(),
        "an identity for each cue, {what}"
    );
    workspace.lists().iter().for_each(|list| {
        assert!(
            list.standby.is_none_or(|id| list.position(id).is_some()),
            "standby in its list, {what}"
        );
        let groups = list.groups();
        (0..list.cues.len()).for_each(|row| {
            let own = groups.extent(row);
            assert!(!own.is_empty(), "extent, {what}");
            (row + 1..own.end).for_each(|inner| {
                assert!(
                    groups.extent(inner).end <= own.end,
                    "nested extents, {what}"
                );
            });
        });
        list.cues
            .iter()
            .filter(|cue| cue.kind.has_target())
            .for_each(|cue| {
                let named = cue.target.is_some_and(|id| workspace.cue(id).is_some());
                assert!(
                    named || workspace.problem(cue).is_some(),
                    "target that is gone reads as a problem, cue {}, {what}",
                    cue.id.0
                );
            });
    });
    invariants::check_state(workspace, what);
}

fn run(seed: u64, steps: usize) {
    let dice = &mut Dice::new(seed);
    let start = show::start();
    let first = shown(&start);
    let mut clipboard = Vec::new();
    let mut seen = HashSet::from([first.clone()]);
    let end = (0..steps).fold(start, |before, index| {
        let command = commands::command(&before, dice, &mut clipboard);
        let what = format!("seed {seed} step {index} {command:?}");
        let after = step(before, &command, &what);
        check(&after, &what);
        seen.insert(shown(&after));
        after
    });
    let last = shown(&end);
    let back = |workspace: Workspace, command: Command, names: &str| {
        (0..=steps).fold(workspace, |workspace, index| {
            let what = format!("seed {seed} {names} {index}");
            let after = step(workspace, &command, &what);
            check(&after, &what);
            assert!(seen.contains(&shown(&after)), "a state it had, {what}");
            after
        })
    };
    let undone = back(end, Command::Undo, "undo");
    assert_eq!(shown(&undone), first, "undo of all, seed {seed}");
    let redone = back(undone, Command::Redo, "redo");
    assert_eq!(shown(&redone), last, "redo of all, seed {seed}");
}

#[test]
fn long_random_sequences_keep_the_show_whole() {
    (1..=8).for_each(|seed| run(seed, 500));
}

#[test]
#[ignore = "sweeps many seeds, set CINQ_SEEDS to the count"]
fn many_random_sequences_keep_the_show_whole() {
    let count: u64 = std::env::var("CINQ_SEEDS")
        .ok()
        .and_then(|text| text.parse().ok())
        .unwrap_or(100);
    (1000..1000 + count).for_each(|seed| run(seed, 600));
}
