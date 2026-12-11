#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Level up with one client, after level-up.sh of
milestone-2/2026-12-10-level-up.

With hard drop on, 28 planned pieces clear ten lines by piece 26, which takes
the score from 380 to 420 and the level from 0 to 1, and piece 28 clears a
line at level 1 for 500.  Pieces 6 and 27, both O, fall by gravity alone,
timed row by row: 48 frames per row at level 0, 43 at level 1, at 60 frames
per second.
"""

from m2 import Game, run, start_client

PLAN = [
    "Right Right Right Right Down",     # 1 S
    "Up Right Right Right Down",        # 2 Z
    "Up Up Up Right Right Down",        # 3 L
    "Up Left Left Down",                # 4 J
    "Up Up Down",                       # 5 T
    "Left Left Left Left",              # 6 O, gravity, 1 line, 40
    "Up Right Right Right Right Down",  # 7 I, 1 line, 80
    "Right Down",                       # 8 S
    "Up Left Down",                     # 9 Z
    "Up Up Right Right Down",           # 10 L
    "Up Up Left Left Left Down",        # 11 J, 1 line, 120
    "Up Up Left Left Left Down",        # 12 T, 1 line, 160
    "Left Left Left Left Down",         # 13 O
    "Right Down",                       # 14 I
    "Up Left Left Down",                # 15 S
    "Up Right Right Right Right Down",  # 16 Z, 2 lines, 260
    "Right Right Right Down",           # 17 L
    "Down",                             # 18 J, 1 line, 300
    "Left Left Left Down",              # 19 T
    "Right Right Right Down",           # 20 O
    "Up Right Right Right Right Down",  # 21 I
    "Down",                             # 22 S, 1 line, 340
    "Left Left Down",                   # 23 Z
    "Up Left Left Left Left Down",      # 24 L
    "Up Up Right Right Right Down",     # 25 J, 1 line, 380
    "Down",                             # 26 T, 1 line (10th), 420, level 1
    "Left Left",                        # 27 O, gravity at level 1
    "Right Right Down",                 # 28 I, 1 line, 420 + 80 = 500
]
GRAVITY = {6: (0, 0.76, 0.84), 27: (1, 0.677, 0.757)}


def scenario(h):
    c = start_client(h)
    g = Game()
    c.expect("s-spawned", g, timeout=20)
    c.press("z", g)
    c.expect("hard-drop-on", g, 3)
    intervals = {}
    for n, keys in enumerate(PLAN, 1):
        step = f"piece-{n:02d}-{g.active.kind}"
        if n not in GRAVITY:
            c.play(step, keys.split(), g, timeout=6)
            continue
        level, low, high = GRAVITY[n]
        c.keys(keys.split(), g)
        interval, rows = c.measure_fall(f"{step}-gravity", g)
        intervals[level] = interval
        h.check(f"main-gravity-level-{level}",
                interval is not None and low <= interval <= high,
                f"{interval and round(interval, 3)} s per row over {rows} "
                f"rows, expected {low} to {high}")
        g.settle()
        c.expect(step, g, 6)
    h.check("main-level-1-faster",
            None not in intervals.values() and len(intervals) == 2
            and intervals[1] < intervals[0] - 0.04,
            f"seconds per row by level: {intervals}")
    h.check("model-final-score", (g.score, g.level) == (500, 1),
            f"the model ends at score {g.score}, level {g.level}")


if __name__ == "__main__":
    run("level-up", (1024, 1080), 1, scenario)
