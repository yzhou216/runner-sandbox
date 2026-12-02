// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use super::{after, output_editing::names, show, typed_setting};
use crate::{
    back::{CueId, OutputId, Place},
    front::{App, Focus, Message, Setting},
};

const MAIN: OutputId = OutputId(1);

/// Returns the interface with the outputs shown, Main and Output 1
fn two() -> App {
    after(
        show(None),
        [Message::ShowOutputs, Message::Add(Place::After, 1)],
    )
}

/// Types `text` into the name field one character at a time, as the window
/// delivers it
fn typed_name(app: App, id: OutputId, text: &str) -> App {
    text.char_indices().fold(app, |app, (end, character)| {
        let typed = format!("{}{character}", &text[..end]);
        typed_setting(app, Setting::OutputName(id), &typed)
    })
}

#[test]
#[ignore = "typing a refused name leaves the output under the prefix typed before the last letter"]
fn a_name_refused_at_its_last_letter_leaves_the_output_under_its_old_name() {
    let app = typed_name(two(), MAIN, "Output 1");
    let left = app.next(Message::Focus(Focus::Next)).0;
    assert!(left.notices.unapplied.is_some());
    assert_eq!(
        names(&left),
        ["Main", "Output 1"],
        "not the prefix \"Output \""
    );
}

#[test]
#[ignore = "clearing the send to the only output left counts the cue as sending to no output"]
fn clearing_the_send_to_the_only_output_left_is_no_send_to_a_gone_output() {
    let (cue, sub) = (CueId(1), OutputId(2));
    let app = typed_setting(two(), Setting::Send(cue, sub), "-3");
    let app = after(app, [Message::Focus(Focus::Cues), Message::Delete(1)]);
    assert_eq!(names(&app), ["Main"]);
    let app = typed_setting(app, Setting::Send(cue, MAIN), "");
    let app = after(app, [Message::Focus(Focus::Cues)]);
    assert_eq!(app.workspace.stranded().count(), 0, "cleared on purpose");
}
