<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: server cleanup checks, tick wrap crash, and two browser clients

`milestone-2/` is a `git archive` of the block-dropping game's `cleanup/server`
branch at `145572b`, with `client/src/board.rs` taken from the `client`
branch so that the demo has a working client.  It keeps the license of its
project.  All jobs run on `ubuntu-24.04`, with `actions/cache` keyed
`milestone-2-ubuntu-24.04-<sha>`.

## Checks

The `checks` job runs the course CI's commands: `cargo fmt --check`,
`cargo clippy -- -D warnings` in `client/` (for `wasm32-unknown-unknown`) and
in `server/`, and the server tests with `cargo nextest run --features test`.

It then adds `tick-wrap/wrap.rs`, a sandbox-only test that runs the test
harness's client and server for 65536 + 1024 frames at 64 Hz (1040 s of game
time) while clearing the board on every fixed step, so the game never ends.
Lightyear's tick is a 16-bit counter, so it wraps after 1024 s.  The test runs
twice: on the snapshot, where it must pass, and with `server/src/net.rs`
replaced by `tick-wrap/net-before.rs` (the heartbeat code before the fix,
which measured time from the tick), where it must fail with
`overflow when subtracting durations`.

## Demo

The `demo` job builds the server and the client, generates the bindings with
`wasm-bindgen` 0.2.115, and runs `demo.sh` under Xvfb: two Firefox windows with
separate profiles, each sent its own keys with `xdotool`, recorded with
`ffmpeg`.

## Runs

- 48676893594: fmt and both clippy runs pass; all 11 server tests pass.  The
  tick wrap test passes after the fix (1039 heartbeats, no disconnect) and
  panics before it with `overflow when subtracting durations`.  Both clients
  connect and play independent games (`demo` artifact).
