// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

use super::greeting;

#[test]
fn greets_the_world_by_default() {
    assert_eq!(greeting(None), "Hello, world!");
}

#[test]
fn greets_a_name() {
    assert_eq!(greeting(Some("Nix")), "Hello, Nix!");
}
