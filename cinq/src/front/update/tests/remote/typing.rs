// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;
use crate::{back::Edit, front::Setting};

const CUE: CueId = CueId(1);

/// Returns the interface with cue 1 selected and playing at -30 dB
fn playing() -> App {
    playable(Some(CUE))
        .send(Command::Edit(CUE, Edit::Level(-30.0)))
        .send(Command::Start(CUE))
}

fn run_level(app: &App) -> Option<f32> {
    app.workspace.active_of(CUE).map(|active| active.level)
}

#[test]
#[ignore = "a command that leaves the selection applies the half-typed level of the field kept"]
fn command_that_leaves_the_field_alone_does_not_apply_the_half_typed_level_of_a_playing_cue() {
    let commands = [
        Remote::Pause,
        Remote::Resume,
        Remote::Stop("2".into()),
        Remote::PauseCue("2".into()),
        Remote::ResumeCue("2".into()),
        Remote::Start("21".into()),
    ];
    for command in commands {
        let typed = typed_setting(playing(), Setting::Level(CUE), "-2");
        let app = remote(typed, command.clone());
        assert_eq!(run_level(&app), Some(-30.0), "{command:?}");
    }
}

#[test]
fn command_for_a_cue_that_no_cue_has_leaves_the_half_typed_level_waiting() {
    let typed = typed_setting(playing(), Setting::Level(CUE), "-2");
    let app = remote(typed, Remote::Stop("99".into()));
    assert!(app.typing.waiting());
    assert_eq!(run_level(&app), Some(-30.0));
}
