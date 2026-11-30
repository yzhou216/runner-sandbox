<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# scrollreversed: trackpad as the default device, from unit tests to a nix-darwin switch on macOS

Tested an unpushed commit of
[scrollreversed](https://github.com/yzhou216/scrollreversed), 08d02f9
"reverser: reverse the trackpad by default", on top of its `darwin-module`
branch (f4a318c).  `scrollreversed/` holds the tree of that commit, and
`scrollreversed.bundle` the branches `master` and `darwin-module`.  The
harness is the one of `scrollreversed/2026-11-29-darwin-module`, with the
configurations of the switch job changed to test the default.

## How

[.github/workflows/scrollreversed-trackpad-default.yml](.github/workflows/scrollreversed-trackpad-default.yml)
runs four jobs:

- `test` (macos-latest, macOS 26.7.2 arm64, Rust 1.100.0): checks that the
  snapshot matches 08d02f9 in the bundle, then runs `cargo test --workspace`,
  `cargo clippy --workspace --all-targets -- -D warnings`,
  `cargo fmt --all --check`, and checks that `--help` shows
  `[default: trackpad]` and not `[default: mouse]`.
- `check` (ubuntu-latest and macos-latest): `nix flake check -L --keep-going`
  of the snapshot, which on Darwin builds the package and runs the
  `darwin-module` check, then `nix fmt` with an empty diff required.  On
  Darwin it renders the manual pages of the package with mandoc and checks
  the default, the sentence on natural scrolling, and the two examples of
  scrollreversed(5).
- `switch` (macos-latest): [darwin/flake.nix](darwin/flake.nix) imports the
  module of the snapshot, and [darwin/test.sh](darwin/test.sh) switches to
  its configurations as the primary user `runner`, as in the earlier
  session.  [probe/observe.swift](probe/observe.swift) posts wheel-like
  events (tags 1 to 3, 5, and 6) and a trackpad-like event (tag 4) and
  compares what the session tap sees with `probe/expected/`.

The switch job, in order:

1. Natural scrolling turned on, a misspelled key, and `lines = 256` fail to
   evaluate.
2. `plain`, the module alone: an empty configuration file, natural scrolling
   0, the daemon logs "reversing trackpad scrolling on both axes", and only
   the trackpad event is reversed
   ([probe/expected/default.txt](probe/expected/default.txt)).
3. `lines`, `settings.lines = 3` without `device`: "reversing trackpad
   scrolling on both axes, and scrolling 3 lines per wheel step", the
   trackpad event reversed and the wheel events in unreversed steps of 3
   lines ([probe/expected/trackpad.txt](probe/expected/trackpad.txt)).
4. `mouse`, `device = "mouse"` and `lines = 3`: the wheel events reversed in
   steps of 3 lines, the trackpad event unchanged
   ([probe/expected/mouse.txt](probe/expected/mouse.txt), the `lines.txt` of
   the earlier session, which was the default then).
5. `disabled`: no agent, process, or package, and nothing reversed
   ([probe/expected/none.txt](probe/expected/none.txt)).

## Runs

| Run | Outcome |
| --- | --- |
| 46333368852 | All four jobs passed: 44 library tests and 1 xtask test, Clippy and both formatting checks clean, every flake check passed on both systems with the `darwin-module` check built on Darwin, the manual pages name the trackpad, and every switch gave the expected events |

For the old default, run 46328293262 of `scrollreversed/2026-11-29-darwin-module`
switched to the same `lines` configuration and saw the mouse reversed.

## Findings

- After the grant through `TCC.db` and a restart of tccd, the waiting daemon
  did not install its tap within 30 seconds this time, and `test.sh grant`
  restarted it with `launchctl kickstart -k`.  In the earlier session it
  picked the grant up in the same process.  The commit does not touch that
  code.
