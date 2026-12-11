#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Line clears and score with one client, after lines-score.sh of
milestone-2/2026-12-10-lines-score.

With hard drop on, 28 pieces follow lines-score.plan: a single (piece 4), a
double (10), a triple (18) and a tetris (28).  After every piece the board,
Next, Score and Level must match the model: 40, 140, 440, then 1640 at
level 1, with the rows above each clear dropped by the rows cleared below.
"""

from pathlib import Path

from m2 import Game, run, start_client

PLAN = Path(__file__).with_name("lines-score.plan")


def read_plan():
    for line in PLAN.read_text().splitlines():
        if line.strip() and not line.startswith("#"):
            piece, clears, *keys = line.split()
            yield piece, int(clears), keys


def scenario(h):
    c = start_client(h)
    g = Game()
    c.expect("s-spawned", g, timeout=20)
    c.press("z", g)
    c.expect("hard-drop-on", g, 3)
    for n, (piece, clears, keys) in enumerate(read_plan(), 1):
        h.check(f"plan-piece-{n:02d}", g.active.kind == piece,
                f"the model has {g.active.kind} where the plan has {piece}")
        c.play(f"piece-{n:02d}-{piece}", keys, g, timeout=6)
        if clears:
            h.check(f"plan-clear-{n:02d}", g.cleared[-1] == clears,
                    f"the model cleared {g.cleared[-1]} lines where the plan "
                    f"clears {clears}; score {g.score}, level {g.level}")


if __name__ == "__main__":
    run("lines-score", (1024, 1080), 1, scenario)
