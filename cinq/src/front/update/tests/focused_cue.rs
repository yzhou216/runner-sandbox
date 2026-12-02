// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use super::{after, show};
use crate::{
    back::{CueId, Place},
    front::{
        App, Message,
        app::{Held, Keyboard},
    },
};

/// Returns the state with cue 4 selected and a closed list of its inspector
/// holding the keyboard, which lets the keys of undo and redo act
fn held() -> App {
    show(Some(CueId(4))).typing_changed(|typing| {
        typing.with_keyboard(Keyboard {
            held: Held {
                any: true,
                ..Held::default()
            },
            ..Keyboard::default()
        })
    })
}

/// Returns how many tasks `message` starts, and whether it moved the
/// selection to another cue
fn acted(app: App, message: Message) -> (usize, bool) {
    let before = app.navigation.selected();
    let (app, task) = app.next(message);
    (task.units(), app.navigation.selected() != before)
}

#[test]
fn a_cue_moved_under_its_field_keeps_the_keyboard_there_and_a_changed_one_takes_it_away() {
    let (stays, changed) = acted(held(), Message::Move(1));
    assert!(!changed, "the moved cue is still the selected one");
    let copied = after(held(), [Message::Copy(1)]);
    let added = after(held(), [Message::Add(Place::After, 1)]);
    [
        ("delete", acted(held(), Message::Delete(1))),
        ("paste", acted(copied, Message::Paste(Place::After, 1))),
        ("undo", acted(added, Message::Undo(1))),
    ]
    .into_iter()
    .for_each(|(what, (units, changed))| {
        assert!(changed, "{what} selects another cue");
        assert_eq!(units, stays + 1, "{what} takes the keyboard from the field");
    });
}
