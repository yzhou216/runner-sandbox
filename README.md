<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: server tests and two browser clients against one server

`milestone-2/` is a `git archive` of the block-dropping game's milestone 2,
with the server and the WebAssembly client implemented (the `client` branch
when it was still stacked on `server`).  It keeps the license of its project.
All jobs run on `ubuntu-24.04`.

## Checks

The `checks` job runs the course CI's commands: `cargo fmt --check`,
`cargo clippy -- -D warnings` in `client/` (for `wasm32-unknown-unknown`) and
in `server/`, and the server tests with `cargo nextest run --features test`.

## Demo

The `demo` job builds the server and the client, generates the bindings with
`wasm-bindgen` 0.2.115, and runs `demo.sh` under Xvfb: it starts the game
server and a web server for `site/`, opens two Firefox windows with separate
profiles side by side, and sends each window its own keys with `xdotool`,
recording the screen with `ffmpeg`.  Without a window manager,
`xdotool windowactivate` fails, so the script focuses each window with
`windowfocus` and a click, then types through XTEST.

## Runs

- 48648418160: fmt and both clippy runs pass; 7 of 11 server tests pass.  The
  replays diverged because the first piece was spawned on connection, which
  started gravity one fixed step before the instructor's recordings.
- 48651539122: with the first piece spawned by `spawn_next_tetromino`, all
  checks pass and all 11 server tests pass.
- 48654565930: both clients connect and show independent games, but sending
  keys failed on `windowactivate`.
- 48657738290: all checks pass; both clients connect and play independent
  games, each moved only by the keys sent to its window (`demo` artifact).
