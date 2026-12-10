<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: hold window with one browser client

`milestone-2/` is a `git archive` of the block-dropping game's milestone 2,
taken from branch `milestone-2/2026-12-10-server` unchanged.  It keeps the
license of its project.  The job runs on `ubuntu-24.04` and restores
compiled dependencies with `actions/cache@v4` under the prefix
`milestone-2-ubuntu-24.04-`.

## Demo

The `demo` job builds the server and the client, generates the bindings with
`wasm-bindgen` 0.2.115, and runs `hold.sh` under Xvfb (960x1080).  The script
writes a copy of `server/config.json` with `"bag":"Deterministic"` (S, Z, L,
J, T, O, I), starts the server with `--config` on it, opens one Firefox
window, focuses it with `xdotool windowfocus` and a click, and types through
XTEST.  It records the screen into `out/hold.mp4` and takes screenshots with
`xwd`, which is fast enough to catch a piece within its 0.8 s lockdown, and
converts them to PNG at the end.  `out/steps.log` lists each key and
screenshot with its time.

Steps and screenshots:

1. `01-before-hold`: active S, Next Z, Hold empty.
2. `x`, `02-after-first-hold`: Hold shows S, Z is active, Next shows L.
3. `Up`, `03-rotated`: Z rotated.
4. `x`, `04-after-swap-back`: S active again, Hold shows the rotated Z,
   Next still L.
5. `z`, `Down`, `05-s-locked`: S hard dropped to (3,0) (4,0) (4,1) (5,1)
   and locked; L spawned, Next J.
6. `Down`, `06-l-landed`: L at (3,2) (4,2) (5,2) (3,3), center (4,2).
7. `x`, `07-after-kick`: the rotated Z placed at center (4,2) would take
   (4,1), an obstacle, so it is kicked up one row to (4,2) (4,3) (5,3)
   (5,4).  Hold shows L, Next still J.
8. `08-end`: Z locked, J spawned, Next T.

## Runs

- 48664777558: all steps show the expected state (`hold` artifact).  In the
  video, frames 373-374 show S at center cell (4,14) replaced by Z at
  center cell (4,14), and frames 396-397 show the rotated Z at center cell
  (4,12) replaced by S at center cell (4,12).
