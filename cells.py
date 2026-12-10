# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Read the tiles of the main board and the Next and Hold windows from a raw
rgb24 frame of a 1024x1080 screen with the game window at the origin.

    cells.py FRAME

Prints "main=", "next=" and "hold=", each followed by the filled cells as
x,y:P, where P is the piece whose color the tile has (S, Z, L, J, T, O, I,
or ? for another color), sorted by row from the top, or "-" when there are
none.  Tiles are sampled next to their bottom-left corner, away from their
labels.  The main board's positions come from the hard-drop session's
cells.py; the side windows are placed relative to it as in setup_board.
"""

import sys

WIDTH, HEIGHT = 1024, 1080

# Tailwind 400 colors of the pieces, from get_tetromino
PIECES = {
    "S": (248, 113, 113),
    "Z": (251, 146, 60),
    "L": (250, 204, 21),
    "J": (74, 222, 128),
    "T": (96, 165, 250),
    "O": (34, 211, 238),
    "I": (192, 132, 252),
}


def piece(data, center):
    x, y = center[0] - 13, center[1] + 13
    rgb = data[(y * WIDTH + x) * 3:(y * WIDTH + x) * 3 + 3]
    if sum(rgb) < 150:
        return None
    name, distance = min(
        ((name, sum((a - b) ** 2 for a, b in zip(rgb, color)))
         for name, color in PIECES.items()),
        key=lambda found: found[1],
    )
    return name if distance < 4000 else "?"


def window(data, width, height, center):
    found = [
        f"{x},{y}:{p}"
        for y in reversed(range(height))
        for x in range(width)
        if (p := piece(data, center(x, y)))
    ]
    return " ".join(found) or "-"


def cells(data):
    main = window(data, 10, 20, lambda x, y: (327 + 40 * x, 207 + 40 * (19 - y)))
    shown = window(data, 5, 5, lambda x, y: (757 + 40 * x, 347 - 40 * y))
    held = window(data, 5, 5, lambda x, y: (757 + 40 * x, 987 - 40 * y))
    return f"main={main} next={shown} hold={held}"


with open(sys.argv[1], "rb") as frame:
    print(cells(frame.read()))
