// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use std::{
    collections::HashSet,
    panic::{AssertUnwindSafe, catch_unwind},
};

use super::super::*;

macro_rules! ensure {
    ($test:expr, $($what:tt)+) => {
        if !$test {
            return Err(format!($($what)+));
        }
    };
}
pub(super) use ensure;

/// Applies a command, telling a panic as a failure
pub(super) fn step(workspace: Workspace, command: &Command) -> Result<Workspace, String> {
    catch_unwind(AssertUnwindSafe(|| workspace.apply(command.clone())))
        .map_err(|_| "a panic in apply".to_owned())
}

/// Returns the lines that two texts do not share, to tell how they differ
pub(super) fn differ(from: &str, to: &str) -> String {
    let (old, new): (HashSet<&str>, HashSet<&str>) = (from.lines().collect(), to.lines().collect());
    let only = |sign: &str, lines: &str, other: &HashSet<&str>| {
        lines
            .lines()
            .filter(|line| !other.contains(line))
            .map(|line| format!("\n{sign} {line}"))
            .collect::<String>()
    };
    only("-", from, &new) + &only("+", to, &old)
}

/// Checks what must hold of the show after any command
pub(super) fn show(workspace: &Workspace) -> Result<(), String> {
    let all: Vec<CueId> = workspace.cues().map(|cue| cue.id).collect();
    let distinct: HashSet<&CueId> = all.iter().collect();
    ensure!(distinct.len() == all.len(), "two cues share an identity");
    workspace.lists().iter().try_for_each(|list| {
        ensure!(
            list.standby.is_none_or(|id| list.position(id).is_some()),
            "standby names a cue that is not in its list"
        );
        let groups = list.groups();
        (0..list.cues.len()).try_for_each(|row| {
            let own = groups.extent(row);
            ensure!(!own.is_empty(), "empty extent at row {row}");
            ensure!(
                (row + 1..own.end).all(|inner| groups.extent(inner).end <= own.end),
                "the extents of rows overlap without nesting, row {row}"
            );
            Ok(())
        })?;
        list.cues
            .iter()
            .filter(|cue| cue.kind.has_target())
            .try_for_each(|cue| {
                let named = cue.target.is_some_and(|id| workspace.cue(id).is_some());
                ensure!(
                    named || workspace.problem(cue).is_some(),
                    "target of cue {} is gone and reads as no problem",
                    cue.id.0
                );
                Ok(())
            })
    })?;
    catch_unwind(AssertUnwindSafe(|| {
        super::super::invariants::check_state(workspace, "");
    }))
    .map_err(|_| "a run is inconsistent".to_owned())
}
