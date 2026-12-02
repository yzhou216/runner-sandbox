// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;

/// Returns the action that typing `keys` one after another completes
fn completed(keymap: &Keymap, keys: &[Press]) -> Option<Action> {
    keys.iter()
        .fold(Outcome::default(), |outcome, &press| {
            keymap.parse(&outcome.pending, press)
        })
        .action
        .map(|(action, _)| action)
}

#[test]
fn every_key_that_the_help_page_lists_acts_as_its_action_in_the_shipped_keymap() {
    let keymap = Keymap::default();
    let wrong: Vec<_> = keymap
        .typable()
        .filter(|&(action, keys)| completed(&keymap, keys) != Some(action))
        .map(|(action, keys)| (action.name(), written(keys)))
        .collect();
    assert!(wrong.is_empty(), "{wrong:?}");
}
