#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Hard drop toggle with one client, after hard-drop.sh of
milestone-2/2026-12-10-hard-drop.

With hard drop off, Down pressed right after a gravity step moves the S piece
one row before the next step.  z turns hard drop on, and Down lands S on the
floor and Z on S, each locked within a moment.  z turns it off again, and
Down moves the L piece one row.
"""

import time

from m2 import Game, run, start_client


def hard_drop(h, c, g, step):
    pressed = time.monotonic()
    c.press("Down", g, gap=0)
    g.settle()
    frame, _, _ = c.expect(step, g, 6)
    took = frame.at - pressed
    h.check(f"main-{step}-time", took < 2.5,
            f"landed and locked {took:.2f} s after Down (0.8 s lockdown; a "
            f"soft drop would take over 10 s)")


def scenario(h):
    c = start_client(h)
    g = Game()
    c.expect("s-spawned", g, timeout=20)
    c.soft_drop("s-soft-drop", g)
    c.expect("s-after-soft-drop", g, 3)

    c.press("z", g)
    c.expect("hard-drop-on", g, 3)
    hard_drop(h, c, g, "s-hard-dropped")
    hard_drop(h, c, g, "z-hard-dropped")

    c.press("z", g)
    c.expect("hard-drop-off-again", g, 3)
    c.soft_drop("l-soft-drop", g)
    c.expect("l-after-soft-drop", g, 3)


if __name__ == "__main__":
    run("hard-drop", (1024, 1080), 1, scenario)
