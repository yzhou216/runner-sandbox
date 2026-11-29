// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Count of the warnings that the sidebar lists and the status bar tells,
//! which the update takes as well, to know when the places of hints move

use super::{App, faults};

pub(super) fn warnings(app: &App) -> usize {
    cue_warnings(app)
        + faults::warnings(app).len()
        + app.problems.listed()
        + usize::from(app.stage.missing(&app.workspace))
        + app.config.problems.len()
}

/// Counts the warnings of the cues in one pass over them, since each of the
/// three checks would otherwise scan every cue, and a cue with two of these
/// warnings counts twice
fn cue_warnings(app: &App) -> usize {
    let workspace = &app.workspace;
    workspace
        .cues()
        .map(|cue| {
            usize::from(workspace.problem(cue).is_some())
                + usize::from(workspace.sends_nowhere(cue))
                + usize::from(workspace.unlit(cue).is_some())
        })
        .sum()
}
