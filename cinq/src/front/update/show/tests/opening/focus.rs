// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;
use crate::front::update::tests::focused_cue::{held_at, keeps_the_keyboard};

#[test]
#[ignore = "opening a show selects its first cue and leaves the keyboard on the field of the old"]
fn opening_a_show_takes_the_keyboard_from_a_field_of_the_show_that_goes() {
    let app = held_at(4);
    let before = app.navigation.selected();
    let read = found(Some(CALM), Some(SHOW), None);
    let (opened, task) = app.next(Message::Opened(Box::new(read)));
    assert_ne!(opened.navigation.selected(), before);
    assert!(!keeps_the_keyboard(task));
}
