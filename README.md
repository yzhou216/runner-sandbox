<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: line clearing and scoring with one browser client

`milestone-2/` is a `git archive` of the block-dropping game's milestone 2,
with the server and the WebAssembly client implemented, copied from branch
`milestone-2/2026-12-10-server`.  It keeps the license of its project.  The
job runs on `ubuntu-24.04`.

## Demo

The `lines-score` job builds the server and the client, generates the
bindings with `wasm-bindgen` 0.2.115, and runs `lines-score.sh` under Xvfb.
The script sets `"bag"` to `"Deterministic"` in `server/config.json`, starts
the server with `--config config.json`, opens one Firefox window, turns hard
drop on with `z`, and places 28 pieces with the keys in `lines-score.plan`.
It takes a screenshot just before the `Down` key of each clearing piece and
1.4 s after it, and records the session into `out/lines-score.mp4`.

The plan clears a single (piece 4), a double (piece 10), a triple (piece 18),
and a tetris (piece 28).  It was found with a beam search over a model of the
game's rotation, movement, and naive gravity, and stays valid if the piece
falls up to 11 rows while its keys are sent.

## Runs

- 48666546212: the single cleared (score 0 to 40), then `ffmpeg` in the
  screenshot function read the rest of the plan from standard input, so the
  later pieces got the wrong keys.
- 48667470369: with `ffmpeg -nostdin` and the plan on its own descriptor,
  all four clears happen as planned.  The score goes 0, 40, 140, 440, 1640,
  and the level goes from 0 to 1 after the tenth line.  The rows above each
  clear drop by the number of cleared rows below them (`lines-score`
  artifact).
