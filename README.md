<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: basic play with one browser client, recorded under Xvfb

`milestone-2/` is the snapshot from branch `milestone-2/2026-12-10-server`,
unchanged.  It keeps the license of its project.  The job runs on
`ubuntu-24.04` and restores the `milestone-2-ubuntu-24.04-` cache.

## Script

`basic.sh` writes a copy of `server/config.json` with
`"bag":"Deterministic"` and starts the server with `--config` on it, serves
`site/`, and opens one Firefox window on a 960x1080 Xvfb display.  The
profile's `user.js` sets `devtools.console.stdout.content`, so the client's
log lands in `firefox.log`.  Keys go through `xdotool` on a timeline counted
from the server's `) connected` line, and `actions.log` lists each key and
screenshot with its time on it.  The screen is recorded into `basic.mp4`.

Timeline: S (rotate with Up, then Space; Right x7 into the wall; Down at 9.2
and 10.8 s; lock), Z (Left x5 into the wall; Down x6; lock), L (Up, Space,
Up, Space; gravity alone; lock), then J spawns with T in the Next window.

## Runs

- 48666405709: the build passes; the script stopped at its first `sleep`, as
  `awk` read `printf "%.3f", d > 0 ? d : 0` as output redirection.
- 48666946568: all moves behave as expected (`basic` artifact).
- 48667904636: same timeline with the pointer moved off the board and
  screenshots of the J spawn (`basic` artifact).  Rows of column 4 per video
  frame: L fell from row 10 to 0 in 7.93 s and J from 18 to 4 in 11.13 s
  (0.79 s per row); J appeared 0.87 s after L landed.  S's two soft drops
  land between gravity steps 0.8 s apart.
