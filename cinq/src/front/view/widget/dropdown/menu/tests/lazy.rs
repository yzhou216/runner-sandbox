// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Tests of a list whose names are made only when they are shown

use std::cell::Cell;

use super::*;

#[test]
fn a_lazy_list_makes_no_name_until_its_chosen_name_is_drawn_or_its_menu_rows_are_built() {
    let keymap = Keymap::default();
    let made = Cell::new(0);
    let list = lazy_dropdown(
        vec![10, 20, 30],
        Some(&20),
        |option: &isize| Message::Step(*option),
        |option: &isize| {
            made.set(made.get() + 1);
            option.to_string()
        },
        2,
        &keymap,
    );
    assert_eq!(made.get(), 0, "building the list and measuring it");
    assert_eq!(list.widest(), 2.0 * crate::front::view::char_width());
    assert_eq!(made.get(), 0);
    assert_eq!(list.names.get(1).as_deref(), Some("20"));
    assert_eq!(made.get(), 1, "only the chosen name");
    assert_eq!(list.names.iter().count(), 3);
    assert_eq!(list.names.get(3), None);
    assert_eq!(made.get(), 4);
}

#[test]
fn a_lazy_list_picks_and_opens_as_a_listed_one_does() {
    let keymap = Keymap::default();
    let list = lazy_dropdown(
        vec![10, 20, 30],
        Some(&10),
        |option: &isize| Message::Step(*option),
        |option: &isize| option.to_string(),
        2,
        &keymap,
    );
    let shared = Shared::default();
    let mut messages = Vec::new();
    Choice::new(&list, &shared).open(&mut Shell::new(&mut messages));
    assert!(shared.is_open());
    assert!(matches!((list.pick)(2), Some(Message::Step(30))));
    assert!((list.pick)(3).is_none());
}
