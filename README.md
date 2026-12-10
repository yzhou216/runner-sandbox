<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: game over by topping out and by Escape with one browser client

`milestone-2/` is the snapshot from `milestone-2/2026-12-10-server`, unchanged
except that `game-over.sh` writes `server/config.json` with the
`"Deterministic"` bag at run time.  It keeps the license of its project.  The
job runs on `ubuntu-24.04` and restores the `milestone-2-ubuntu-24.04-` cache.

`game-over.sh` starts the server with `--config config.json`, one Firefox
client under Xvfb (console printed to stdout through
`devtools.console.stdout.content`, each line prefixed with its Unix time),
and records the screen with `ffmpeg`.  It turns on hard drop, places S, Z, L,
J, T and O so that the O clears the bottom row (score 40), then hard drops
every later piece where it spawns until the next piece cannot spawn.  In the
new game it moves and drops two pieces, then presses Escape.  The `game-over`
artifact holds the screenshots, `game-over.mp4`, `server.log`,
`firefox.log` and `timeline.txt`.

## Runs

- 48664777179: no line cleared; game over after the ninth drop, the client
  reconnected and got a fresh game; Escape did the same.
- 48668211613: score 40 before the game over.  The S (piece 15) locked at
  rows 17 and 18, the Z could not spawn, and the server link list went from
  `[103v0]` to `[]` (23:04:59.9).  The client logged `Disconnected` at
  23:05:00.155, retried at 23:05:01.188, and the server logged
  `Client 102v1 ... connected` at 23:05:01.196.  For about 1.5 s the board and
  the Next window were empty while `Score: 40` and `Hard Drop: On` stayed;
  the new game then showed `Score: 0`, `Hard Drop: Off`, and no leftover
  pieces.  Escape at 23:05:30.673 removed link `102v1`, the client reconnected
  as `103v2` at 23:05:31.230 and got another fresh game.  No panic in the
  browser console.
