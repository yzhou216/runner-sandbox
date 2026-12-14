#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Hold window with one client, after hold.sh of milestone-2/2026-12-10-hold.

The first hold stores S and brings in Z from the Next window, which then
shows L.  Z is rotated and swapped back for S.  S is hard dropped, L lands on
it, and before L locks it is swapped for the rotated Z, which overlaps S at
L's center and is kicked up one row.  Later J is held and L comes back.
"""

from m2 import Game, run, start_client


def scenario(h):
    c = start_client(h)
    g = Game()
    c.expect("s-spawned", g, timeout=20)
    c.press("x", g)
    c.expect("first-hold", g, 3)
    c.press("Up", g)
    c.expect("z-rotated", g, 3)
    c.press("x", g)
    c.expect("swapped-back", g, 3)

    c.press("z", g)
    c.expect("hard-drop-on", g, 3)
    c.press("Down", g)
    g.settle()
    c.expect("s-locked-l-spawned", g, 5)

    # L locks 0.8 s after it lands, so the swap follows the drop at once.  Z,
    # kicked up onto S, cannot fall and locks when that time is up, so the
    # capture starts before the keys.
    capture = c.stream()
    c.press("Down", g, gap=0.2)
    c.press("x", g, gap=0)
    c.expect("kicked-up", g, 3, exact=True, stream=capture)
    g.settle()
    c.expect("z-locked-j-spawned", g, 5)

    c.press("x", g)
    c.expect("j-held-l-back", g, 3)
    c.press("Down", g)
    g.settle()
    c.expect("l-locked-t-spawned", g, 5)


if __name__ == "__main__":
    run("hold", (1024, 1080), 1, scenario)
