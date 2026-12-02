// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use super::{held, opened_with, texts};
use crate::front::keymap::{Keymap, declared};

fn vi_with(entries: &str) -> Keymap {
    declared(&format!("from = \"vi\"\n{entries}"))
}

#[test]
#[ignore = "the menu hint names a sequence for pick, which only a single key does"]
fn an_open_menu_hints_no_sequence_for_the_key_of_pick() {
    let told = texts(&opened_with(vi_with("pick = \"g p\""), true, false));
    assert!(!told.contains(&"gp: pick".to_owned()), "{told:?}");
}

#[test]
#[ignore = "the field hint names a sequence for next_field, which only a single key does"]
fn a_field_hints_no_sequence_for_the_key_of_next_field() {
    let told = texts(&held(vi_with("next_field = [\"g n\", \"Tab\"]"), true));
    assert!(!told.contains(&"gn: next field".to_owned()), "{told:?}");
}

#[test]
#[ignore = "the bar hints a letter for Panic and cancel in a field, where a letter types"]
fn a_text_field_hints_no_letter_that_it_takes_for_typing() {
    let panic = texts(&held(vi_with("panic = [\"W\", \"Escape\"]"), true));
    assert!(!panic.contains(&"W: Panic".to_owned()), "{panic:?}");
    let leave = texts(&held(vi_with("cancel = [\"Q\", \"Control+c\"]"), true));
    assert!(!leave.contains(&"Q: leave".to_owned()), "{leave:?}");
}
