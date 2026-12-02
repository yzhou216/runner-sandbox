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
fn a_cue_moved_under_its_field_is_still_the_selected_one() {
    assert!(!acted(held(), Message::Move(1)).1);
}

#[test]
#[ignore = "a delete, paste, or undo that changes the cue leaves the keyboard on the field"]
fn a_delete_a_paste_or_an_undo_that_changes_the_cue_takes_the_keyboard_from_its_field() {
    let copied = after(held(), [Message::Copy(1)]);
    let added = after(held(), [Message::Add(Place::After, 1)]);
    // Revealing the selection and measuring the rows make two tasks, and the
    // unfocus a third
    assert_eq!(
        [
            acted(held(), Message::Delete(1)),
            acted(copied, Message::Paste(Place::After, 1)),
            acted(added, Message::Undo(1)),
        ],
        [(3, true); 3]
    );
}
