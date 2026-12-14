#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Basic moves with one client, after basic.sh of milestone-2/2026-12-10-basic.

S: rotate with Up and with Space, move right into the wall, soft drop twice,
and lock on the floor.  Z: move left into the wall, soft drop six times, and
lock.  L: four rotations back to the spawn orientation, then gravity alone,
timed row by row.  J then spawns with T in the Next window.
"""

from m2 import Game, run, start_client


def scenario(h):
    c = start_client(h)
    g = Game()
    c.expect("s-spawned", g, timeout=20)
    c.press("Up", g)
    c.expect("s-rotated-up", g, 3)
    c.press("space", g)
    c.expect("s-rotated-space", g, 3)
    c.keys(["Right"] * 4, g)
    c.expect("s-moved-right", g, 3)
    c.keys(["Right"] * 3, g)
    c.expect("s-right-wall", g, 3)
    c.keys(["Down"] * 2, g)
    g.settle()
    c.expect("s-locked-z-spawned", g, 25)

    c.keys(["Left"] * 5, g)
    c.expect("z-left-wall", g, 3)
    c.keys(["Down"] * 6, g)
    c.expect("z-soft-dropped", g, 3)
    g.settle()
    c.expect("z-locked-l-spawned", g, 25)

    for n, key in enumerate(["Up", "space", "Up", "space"], 1):
        c.press(key, g)
        c.expect(f"l-rotated-{n}", g, 3)
    interval, rows = c.measure_fall("l-gravity", g)
    h.check("main-gravity-level-0",
            interval is not None and 0.76 <= interval <= 0.84,
            f"{interval and round(interval, 3)} s per row over {rows} rows, "
            f"expected 0.8 (48 frames at 60 per second)")
    g.settle()
    c.expect("l-locked-j-spawned", g, 5)


if __name__ == "__main__":
    run("basic", (1024, 1080), 1, scenario)
