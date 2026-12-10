<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: leveling up from level 0 to 1 in a browser client

`milestone-2/` is a `git archive` of the block-dropping game's milestone 2,
copied from branch `milestone-2/2026-12-10-server`.  It keeps the license of
its project.  The job runs on `ubuntu-24.04`.

`level-up.sh` starts the server with the deterministic bag and plays 28
planned pieces in one Firefox client under Xvfb, with hard drop on.
The 6th piece (level 0) and the 27th (level 1), both O pieces that fall 18
rows, fall by gravity alone.  The job records the screen into `level-up.mp4`
and takes a screenshot after each piece (`level-up` artifact).

## Runs

- 48665100663 (cold cache): every piece landed where planned.  Score and
  level after the 25th piece: 380, level 0; after the 26th, which clears the
  10th line: 420, level 1; after the 28th, a single at level 1: 500
  (40 x 2).  Measured from the video's frames, the O piece fell 14 rows in
  11.20 s at level 0 (0.800 s per row) and 15 rows in 10.73 s at level 1
  (0.716 s per row, against 43/60 = 0.717).
