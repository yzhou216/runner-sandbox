// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use super::{after, show, typed_setting, with_sound};
use crate::{
    back::{Command, CueId, Edit},
    front::{App, Message, Setting},
};

const CUE: CueId = CueId(1);

/// Returns the interface with cue 1 playing at -30 dB
fn playing() -> App {
    let app = with_sound(show(Some(CUE)));
    let workspace = app.workspace.apply(Command::Edit(CUE, Edit::Level(-30.0)));
    after(App { workspace, ..app }, [Message::Go])
}

fn run_level(app: &App) -> Option<f32> {
    app.workspace.active_of(CUE).map(|active| active.level)
}

#[test]
#[ignore = "a click inside the level field applies the half-typed level to a playing cue"]
fn click_in_a_level_field_does_not_move_a_playing_cue_by_the_half_typed_level() {
    let typed = typed_setting(playing(), Setting::Level(CUE), "-2");
    let clicked = after(typed, [Message::Clicked]);
    assert_eq!(run_level(&clicked), Some(-30.0));
}

#[test]
#[ignore = "a click inside the File field stops a playing cue at the half-typed path"]
fn click_in_the_file_field_does_not_stop_a_playing_cue_at_the_half_typed_path() {
    let typed = typed_setting(playing(), Setting::File(CUE), "sound.og");
    let clicked = after(typed, [Message::Clicked]);
    assert!(clicked.workspace.active_of(CUE).is_some());
}

#[test]
#[ignore = "a click drops a level that reads as none and tells nothing"]
fn click_never_drops_typed_text_without_a_word() {
    let typed = typed_setting(playing(), Setting::Level(CUE), "loud");
    let clicked = after(typed, [Message::Clicked]);
    assert!(clicked.typing.typed().is_some() || clicked.notices.unapplied.is_some());
}
