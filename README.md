<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: hard drop toggle with one browser client

`milestone-2/` is a `git archive` of the block-dropping game's milestone 2,
taken from branch `milestone-2/2026-12-10-server`.  It keeps the license of
its project and is unchanged; `hard-drop.sh` only rewrites
`server/config.json` on the runner to use the `Deterministic` bag.  The job
runs on `ubuntu-24.04` and restores the `milestone-2-ubuntu-24.04-` cache.

## Demo

The `hard-drop` job builds the server and the client, generates the bindings
with `wasm-bindgen` 0.2.115, and runs `hard-drop.sh` under Xvfb: it starts
the server with `--config config.json`, opens one Firefox window, records the
screen with `ffmpeg`, and sends keys with `xdotool` (focus by click and
`windowfocus`, as in the server branch's `demo.sh`).

- `01-off`: the S piece falls with "Hard Drop: Off".
- `02`, `03`: `cells.py --soft-down` watches the screen, presses Down right
  after gravity moves the piece, and saves both frames; Down moves the piece
  one row, well within one gravity interval of 0.8 s.
- `04-on`: z turns the text to "Hard Drop: On".
- `05`: Down lands the S piece on the floor (rows 0 and 1).
- `06`, `07`: the next piece, Z, spawns and Down lands it on the S piece
  (rows 2 and 3).
- `08-off-again`: z turns the text back to "Hard Drop: Off" while the L piece
  falls.
- `09`, `10`: Down moves the L piece one row.

`cells.log` lists the filled board cells of each screenshot, read from the
tile colors by `cells.py`, and `soft-down.log` the times of both soft drops.

## Runs

- 48664415712: hard drop works; the soft drop screenshots show two rows
  because gravity also moved the piece between them, while the video shows
  the two moves one frame apart.
- 48667639360: the first soft drop's second screenshot was taken before the
  move arrived; polling with one `ffmpeg` per frame detected gravity 0.58 s
  late.
- 48668501189: all steps shown.  Soft drops moved the piece one row 0.21 s
  after the key, 0.23 s after gravity; hard drops landed the S piece at rows
  0 to 1 and the Z piece on it at rows 2 to 3 (`hard-drop` artifact).
