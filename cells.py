# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Print the filled cells of the main board in a raw screenshot.

Takes a 1024x1080 rgb24 frame of the game window placed at the origin, and
prints the cells whose tiles are colored as "x,y" pairs, sorted by row from
the top.  Tiles are sampled next to their corner, away from their labels.
"""

import sys

WIDTH = 1024

with open(sys.argv[1], "rb") as frame:
    data = frame.read()


def colored(center, row):
    px = center - 13
    py = 207 + 40 * (19 - row) + 13
    r, g, b = data[(py * WIDTH + px) * 3:(py * WIDTH + px) * 3 + 3]
    return r + g + b > 200 and max(r, g, b) - min(r, g, b) > 40


cells = [
    f"{x},{y}"
    for y in reversed(range(20))
    for x in range(10)
    if colored(327 + 40 * x, y)
]
print(" ".join(cells) or "empty")
