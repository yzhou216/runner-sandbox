# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Read the filled cells of the main board from the screen.

The game window is 1024x1080 and placed at the origin.  Tiles are sampled
next to their corner, away from their labels, and cells are printed as "x,y"
pairs, sorted by row from the top.

    cells.py FRAME
        Print the cells of a raw rgb24 frame.

    cells.py --soft-down BEFORE AFTER
        Watch the screen until gravity moves the piece, press Down at once,
        and wait for the move that follows.  Saves the frames right after
        both moves as raw files and prints the cells and times of both.
"""

import os
import subprocess
import sys
import time

WIDTH, HEIGHT = 1024, 1080
FRAME = WIDTH * HEIGHT * 3


def cells(data):
    def colored(center, row):
        x = center - 13
        y = 207 + 40 * (19 - row) + 13
        r, g, b = data[(y * WIDTH + x) * 3:(y * WIDTH + x) * 3 + 3]
        return r + g + b > 200 and max(r, g, b) - min(r, g, b) > 40

    found = [
        f"{x},{y}"
        for y in reversed(range(20))
        for x in range(10)
        if colored(327 + 40 * x, y)
    ]
    return " ".join(found) or "empty"


def frames():
    grab = subprocess.Popen(
        ["ffmpeg", "-loglevel", "error", "-f", "x11grab", "-framerate", "30",
         "-video_size", f"{WIDTH}x{HEIGHT}", "-i", os.environ["DISPLAY"],
         "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
        stdout=subprocess.PIPE,
    )
    try:
        while (data := grab.stdout.read(FRAME)) and len(data) == FRAME:
            yield time.monotonic(), data
    finally:
        grab.kill()


def next_change(stream, shown, timeout):
    deadline = time.monotonic() + timeout
    for at, data in stream:
        if cells(data) != shown:
            return at, data
        if at > deadline:
            sys.exit(f"no change from {shown} in {timeout} s")
    sys.exit("the capture ended")


def soft_down(before, after):
    stream = frames()
    _, first = next(stream)
    start = time.monotonic()
    gravity_at, gravity = next_change(stream, cells(first), 2.0)
    subprocess.run(["xdotool", "key", "Down"], check=True)
    pressed_at = time.monotonic()
    moved_at, moved = next_change(stream, cells(gravity), 2.0)
    for path, data in ((before, gravity), (after, moved)):
        with open(path, "wb") as out:
            out.write(data)
    print(f"gravity at {gravity_at - start:.3f} s: {cells(gravity)}")
    print(f"Down pressed at {pressed_at - start:.3f} s")
    print(f"moved at {moved_at - start:.3f} s: {cells(moved)}")


if sys.argv[1] == "--soft-down":
    soft_down(sys.argv[2], sys.argv[3])
else:
    with open(sys.argv[1], "rb") as frame:
        print(cells(frame.read()))
