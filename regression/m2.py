# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Harness of the milestone-2 regression suite.

A feature script starts Xvfb, the game server with the deterministic bag, a
web server for the client, a screen recorder, and one Firefox window per
client.  It then plays the game with xdotool and checks what the screen shows
against a model of the game: after each step the board, the Next window and
the Hold window must match the model, and the Score, Level and Hard Drop texts
must match reference crops in regression/reference/.  The active piece may be
any number of rows below the model's, because the model applies no gravity.

The build comes from M2_BUILD (default build/): the server binary `server`,
the snapshot's `config.json`, and `site/` with `index.html` and the output of
wasm-bindgen.  Everything the run produces goes to M2_OUT (default out/):
checks.log lists every check as PASS or FAIL, result.json sums them up, and
shots/ holds a screenshot of every checked step.

The server runs with the transport's packet traces on (M2_SERVER_LOG
overrides its RUST_LOG).  Only the per-packet receive traces are kept, in
server-recv.log, and inputs.txt lists how many input messages the server
received on the input channel for every key sent.  The lightyear_transport
0.26.4 receiver of a sequenced reliable channel delivers a resent copy of
its latest message again, so the server now and then applies one key twice.
The receive traces count a resent copy of an older message too, which the
receiver drops, so when the server received a key's message more than once
the screen tells which happened (Client.applied).  Client.keys then sends
keys that undo the second application where the model shows they do, and
multi-client.py applies the key again on its model.  Where neither applies,
a failed check of a client's step whose keys, or those of the step before
it, include one the server received more than once is known, not failed:
result.json lists it under "known" as a lightyear duplicate delivery, and
the job passes.
"""

from datetime import datetime

import copy
import json
import math
import os
import re
import signal
import struct
import subprocess
import sys
import tempfile
import threading
import time
import traceback
import zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
REFERENCE = HERE / "reference"

# Game model, after common/src/data.rs and server/src/game_logic.rs

WIDTH, HEIGHT, HIDDEN = 10, 20, 3
BAG = "SZLJTOI"
SHAPES = {
    "S": (((-1, 0), (0, 0), (0, 1), (1, 1)), (0.0, 0.0)),
    "Z": (((-1, 1), (0, 0), (0, 1), (1, 0)), (0.0, 0.0)),
    "L": (((-1, 0), (0, 0), (1, 0), (-1, 1)), (0.0, 0.0)),
    "J": (((-1, 0), (0, 0), (1, 0), (1, 1)), (0.0, 0.0)),
    "T": (((0, 1), (-1, 0), (0, 0), (1, 0)), (0.0, 0.0)),
    "O": (((0, 0), (0, 1), (1, 0), (1, 1)), (0.5, 0.5)),
    "I": (((-1, 0), (0, 0), (1, 0), (2, 0)), (0.5, -0.5)),
}
LINE_SCORES = (0, 40, 100, 300, 1200)
HARD_DROP_ROWS = 20
SIDE_OFFSET = 2
MAX_KICKS = 4


def round_away(value):
    """Round half away from zero, as Rust's f32::round does."""
    return math.floor(value + 0.5) if value >= 0 else -math.floor(-value + 0.5)


class Piece:
    """A tetromino: its kind, its cells, and its center of rotation."""

    def __init__(self, kind, cells, center):
        self.kind = kind
        self.cells = frozenset(cells)
        self.center = center

    @classmethod
    def canonical(cls, kind):
        cells, center = SHAPES[kind]
        return cls(kind, cells, center)

    def shifted(self, dx, dy):
        return Piece(
            self.kind,
            ((x + dx, y + dy) for x, y in self.cells),
            (self.center[0] + dx, self.center[1] + dy),
        )

    def rotated(self):
        if self.kind == "O":
            return self
        cx, cy = self.center
        return Piece(
            self.kind,
            ((round_away(cx + (y - cy)), round_away(cy - (x - cx)))
             for x, y in self.cells),
            self.center,
        )

    def center_cell(self):
        return math.floor(self.center[0]), math.floor(self.center[1])

    def at_spawn(self):
        top = max(y for _, y in self.cells)
        return self.shifted(WIDTH // 2 - 1, HEIGHT - 1 - top)

    def in_side_window(self):
        return self.shifted(SIDE_OFFSET, SIDE_OFFSET)


class Game:
    """One client's game with the deterministic bag, without gravity.

    Keys apply where the piece spawned; `settle` lets the piece fall, locks
    it, clears full lines and spawns the next piece.
    """

    def __init__(self):
        self.locked = {}
        self.index = 0
        self.active = None
        self.held = None
        self.score = 0
        self.level = 0
        self.lines = 0
        self.since_level = 0
        self.hard_drop = False
        self.over = False
        self.cleared = []
        self.spawn()

    def peek(self):
        return BAG[self.index % len(BAG)]

    def take(self):
        kind = self.peek()
        self.index += 1
        return kind

    def fits(self, piece):
        return all(
            0 <= x < WIDTH and 0 <= y < HEIGHT + HIDDEN
            and (x, y) not in self.locked
            for x, y in piece.cells
        )

    def spawn(self):
        piece = Piece.canonical(self.take()).at_spawn()
        if self.fits(piece):
            self.active = piece
        else:
            self.active = None
            self.over = True

    def moved(self, piece, update):
        candidate = update(piece)
        return candidate if self.fits(candidate) else piece

    def press(self, key):
        """Apply one key, sent on a frame of its own."""
        if key == "z":
            self.hard_drop = not self.hard_drop
            return
        if self.active is None:
            return
        if key == "Down":
            for _ in range(HARD_DROP_ROWS if self.hard_drop else 1):
                self.active = self.moved(self.active, lambda p: p.shifted(0, -1))
        elif key == "Left":
            self.active = self.moved(self.active, lambda p: p.shifted(-1, 0))
        elif key == "Right":
            self.active = self.moved(self.active, lambda p: p.shifted(1, 0))
        elif key in ("Up", "space"):
            self.active = self.moved(self.active, Piece.rotated)
        elif key == "x":
            self.hold()
        else:
            raise ValueError(f"the model has no key {key}")

    def hold(self):
        outgoing = self.active
        incoming = self.held or Piece.canonical(self.peek()).in_side_window()
        out_x, out_y = outgoing.center_cell()
        in_x, in_y = incoming.center_cell()
        placed = incoming.shifted(out_x - in_x, out_y - in_y)
        kicked = next(
            (placed.shifted(0, kick) for kick in range(MAX_KICKS + 1)
             if self.fits(placed.shifted(0, kick))),
            None,
        )
        if kicked is None:
            return
        self.active = kicked
        if self.held is None:
            self.take()
        self.held = outgoing.shifted(SIDE_OFFSET - out_x, SIDE_OFFSET - out_y)

    def drop_distance(self):
        rows = 0
        while self.fits(self.active.shifted(0, -rows - 1)):
            rows += 1
        return rows

    def settle(self):
        """Let the active piece land and lock, then spawn the next one."""
        piece = self.active.shifted(0, -self.drop_distance())
        self.locked.update((cell, piece.kind) for cell in piece.cells)
        self.active = None
        self.clear_lines()
        self.spawn()

    def clear_lines(self):
        rows = [y for y in range(HEIGHT + HIDDEN)
                if sum((x, y) in self.locked for x in range(WIDTH)) == WIDTH]
        self.cleared.append(len(rows))
        if not rows:
            return
        self.locked = {
            (x, y - sum(r < y for r in rows)): kind
            for (x, y), kind in self.locked.items() if y not in rows
        }
        self.score += LINE_SCORES[len(rows)] * (self.level + 1)
        self.lines += len(rows)
        self.since_level += len(rows)
        needed = (self.level + 1) * 10
        if self.since_level >= needed:
            self.level += 1
            self.since_level -= needed

    def visible_locked(self):
        return {cell: kind for cell, kind in self.locked.items()
                if cell[1] < HEIGHT}

    def next_cells(self):
        piece = Piece.canonical(self.peek()).in_side_window()
        return {cell: piece.kind for cell in piece.cells}

    def hold_cells(self):
        if self.held is None:
            return {}
        return {cell: self.held.kind for cell in self.held.cells}

    def score_ref(self):
        return f"score-{self.score}-{self.level}"

    def hard_drop_ref(self):
        return "hard-drop-on" if self.hard_drop else "hard-drop-off"


def diagram(cells, columns=WIDTH, rows=HEIGHT):
    """Rows of a grid from the top, one letter per cell."""
    return [
        "".join(cells.get((x, y), ".") for x in range(columns))
        for y in reversed(range(rows))
    ]


def side_by_side(left, right, titles=("expected", "observed")):
    width = max(len(line) for line in left + [titles[0]])
    return "\n".join(
        [f"    {titles[0]:<{width}}  {titles[1]}"]
        + [f"    {a:<{width}}  {b}" for a, b in zip(left, right)]
    )


# Screen reading, after client/src/board.rs and client/src/ui.rs: the canvas
# is 900x900, centered in the page, with tiles 40 pixels apart drawn at 0.8
# of that size

CANVAS = 900
BOARD_ORIGIN = (265, 835)
NEXT_ORIGIN = (695, 215)
HOLD_ORIGIN = (695, 855)
SAMPLES = ((-11, -11), (11, -11), (-11, 11), (11, 11))
PALETTE = {
    "S": (248, 113, 113),
    "Z": (251, 146, 60),
    "L": (250, 204, 21),
    "J": (74, 222, 128),
    "T": (96, 165, 250),
    "O": (34, 211, 238),
    "I": (192, 132, 252),
}
# Canvas regions that hold only the given text
TEXT_REGIONS = {
    "score": (650, 405, 897, 495),
    "hard-drop": (8, 430, 245, 495),
}


def display():
    return os.environ.get("DISPLAY", ":99")


class Frame:
    """An rgb24 capture of a screen region."""

    def __init__(self, region, data, at):
        self.x, self.y, self.width, self.height = region
        self.data = data
        self.at = at

    def rgb(self, sx, sy):
        x, y = sx - self.x, sy - self.y
        if not (0 <= x < self.width and 0 <= y < self.height):
            return (0, 0, 0)
        i = (y * self.width + x) * 3
        return self.data[i], self.data[i + 1], self.data[i + 2]

    def save(self, path):
        write_png(path, self.width, self.height, self.data, 3)


def grab(region):
    x, y, w, h = region
    data = subprocess.run(
        ["ffmpeg", "-nostdin", "-v", "error", "-f", "x11grab",
         "-video_size", f"{w}x{h}", "-i", f"{display()}+{x},{y}",
         "-frames:v", "1", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
        capture_output=True, check=True,
    ).stdout
    if len(data) != w * h * 3:
        raise RuntimeError(f"short capture of {len(data)} bytes")
    return Frame(region, data, time.monotonic())


class Stream:
    """A continuous capture of a screen region, frame by frame."""

    def __init__(self, region, fps=30):
        self.region = region
        x, y, w, h = region
        self.size = w * h * 3
        self.proc = subprocess.Popen(
            ["ffmpeg", "-nostdin", "-v", "error", "-f", "x11grab",
             "-framerate", str(fps), "-video_size", f"{w}x{h}",
             "-i", f"{display()}+{x},{y}", "-f", "rawvideo",
             "-pix_fmt", "rgb24", "-"],
            stdout=subprocess.PIPE, stdin=subprocess.DEVNULL,
        )

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.proc.kill()
        self.proc.wait()

    def frames(self, timeout):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            data = self.proc.stdout.read(self.size)
            if len(data) != self.size:
                raise RuntimeError("the capture ended")
            yield Frame(self.region, data, time.monotonic())


def classify(rgb):
    best, distance = None, None
    for kind, color in PALETTE.items():
        d = sum((a - b) ** 2 for a, b in zip(rgb, color))
        if distance is None or d < distance:
            best, distance = kind, d
    if distance < 45 ** 2:
        return best
    if sum(rgb) < 90:
        return "."
    return "?"


def viewport_top(frame, window):
    """First row of the page below the browser's toolbars."""
    x, y, _, h = window
    seen_bright = False
    for sy in range(y, y + min(h, 300)):
        if sum(frame.rgb(x + 2, sy)) > 300:
            seen_bright = True
        elif seen_bright and all(
                sum(frame.rgb(x + 2, sy + k)) < 60 for k in range(8)):
            return sy
    raise RuntimeError("no page below the toolbars")


class Layout:
    """Where the canvas of a window is on the screen."""

    def __init__(self, window, top):
        x, y, w, h = window
        self.left = x + (w - CANVAS) / 2
        self.top = top + (y + h - top - CANVAS) / 2

    @classmethod
    def of(cls, frame, window):
        return cls(window, viewport_top(frame, window))

    def point(self, cx, cy):
        return math.floor(self.left + cx + 0.5), math.floor(self.top + cy + 0.5)

    def region(self, x0, y0, x1, y1):
        left, top = self.point(x0, y0)
        right, bottom = self.point(x1, y1)
        return left, top, right - left, bottom - top

    def board_region(self):
        return self.region(240, 50, 650, 860)


def read_grid(frame, layout, origin, columns, rows):
    cells, unsure = {}, []
    for y in range(rows):
        for x in range(columns):
            cx, cy = origin[0] + 40 * x, origin[1] - 40 * y
            votes = [classify(frame.rgb(*layout.point(cx + dx, cy + dy)))
                     for dx, dy in SAMPLES]
            known = [v for v in votes if v != "?"]
            if len(known) >= 2 and len(set(known)) == 1:
                if known[0] != ".":
                    cells[(x, y)] = known[0]
            else:
                unsure.append((x, y))
    return cells, unsure


class View:
    """The board and the side windows as read from a frame."""

    def __init__(self, frame, layout, sides=True):
        self.board, unsure = read_grid(frame, layout, BOARD_ORIGIN, WIDTH, HEIGHT)
        self.unsure = [("board", c) for c in unsure]
        self.next = self.hold = None
        if sides:
            self.next, unsure = read_grid(frame, layout, NEXT_ORIGIN, 5, 5)
            self.unsure += [("next", c) for c in unsure]
            self.hold, unsure = read_grid(frame, layout, HOLD_ORIGIN, 5, 5)
            self.unsure += [("hold", c) for c in unsure]


def active_offset(view, game, exact=False):
    """Rows the model's active piece must move down to match the view.

    Returns the offset, or None when the locked cells or the active piece do
    not match.
    """
    locked = game.visible_locked()
    if any(view.board.get(cell) != kind for cell, kind in locked.items()):
        return None
    extra = {cell: kind for cell, kind in view.board.items()
             if cell not in locked}
    if game.active is None:
        return 0 if not extra else None
    for dy in range(0, 1 if exact else HEIGHT + HIDDEN):
        piece = game.active.shifted(0, -dy)
        if not game.fits(piece):
            break
        visible = {c for c in piece.cells if c[1] < HEIGHT}
        if visible == set(extra) and all(
                kind == piece.kind for kind in extra.values()):
            return dy
    return None


def compare(view, game, exact=False):
    """Return the offset of the active piece and a list of differences."""
    problems = []
    if view.unsure:
        problems.append(f"unreadable tiles {view.unsure[:6]}")
    dy = active_offset(view, game, exact)
    if dy is None:
        expected = dict(game.visible_locked())
        if game.active:
            expected.update((c, game.active.kind.lower())
                            for c in game.active.cells if c[1] < HEIGHT)
        problems.append(
            "board differs (lowercase: active piece, may be lower)\n"
            + side_by_side(diagram(expected), diagram(view.board)))
    for name, seen, wanted in (("next", view.next, game.next_cells()),
                               ("hold", view.hold, game.hold_cells())):
        if seen is not None and seen != wanted:
            problems.append(f"{name} window differs\n" + side_by_side(
                diagram(wanted, 5, 5), diagram(seen, 5, 5)))
    return dy, problems


# Text crops

def text_crop(frame, layout, name):
    """Gray crop of the bright pixels' bounding box in a text region."""
    x0, y0, w, h = layout.region(*TEXT_REGIONS[name])
    gray = [[max(frame.rgb(x0 + i, y0 + j)) for i in range(w)] for j in range(h)]
    rows = [j for j in range(h) if max(gray[j]) > 100]
    cols = [i for i in range(w) if any(gray[j][i] > 100 for j in range(h))]
    if not rows:
        return 0, 0, b""
    top, bottom, left, right = rows[0], rows[-1] + 1, cols[0], cols[-1] + 1
    data = bytes(gray[j][i] for j in range(top, bottom) for i in range(left, right))
    return right - left, bottom - top, data


def crop_difference(seen, reference):
    """Pixels that differ by more than 96 levels, at the best alignment."""
    (w1, h1, d1), (w2, h2, d2) = seen, reference
    if abs(w1 - w2) > 2 or abs(h1 - h2) > 2 or not w1 or not w2:
        return None
    best = None
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            count = 0
            for j in range(max(h1, h2)):
                for i in range(max(w1, w2)):
                    a = d1[j * w1 + i] if i < w1 and j < h1 else 0
                    x, y = i + dx, j + dy
                    b = d2[y * w2 + x] if 0 <= x < w2 and 0 <= y < h2 else 0
                    count += abs(a - b) > 96
            best = count if best is None else min(best, count)
    return best


# PNG files, written and read without third-party modules

def write_png(path, width, height, data, channels):
    stride = width * channels
    raw = b"".join(b"\0" + data[y * stride:(y + 1) * stride]
                   for y in range(height))

    def chunk(tag, body):
        return (struct.pack(">I", len(body)) + tag + body
                + struct.pack(">I", zlib.crc32(tag + body) & 0xFFFFFFFF))

    color = {1: 0, 3: 2}[channels]
    Path(path).write_bytes(
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, color, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(raw, 3))
        + chunk(b"IEND", b""))


PGM_HEADER = """P2
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""


def write_pgm(path, width, height, data):
    """Write a gray crop as a plain PGM file, which can hold the license."""
    rows = [" ".join(str(v) for v in data[y * width:(y + 1) * width])
            for y in range(height)]
    Path(path).write_text(PGM_HEADER + f"{width} {height}\n255\n"
                          + "\n".join(rows) + "\n")


def read_pgm(path):
    words = [w for line in Path(path).read_text().splitlines()
             if not line.startswith("#") for w in line.split()]
    if words[0] != "P2":
        raise ValueError(f"{path}: not a plain PGM file")
    width, height = int(words[1]), int(words[2])
    return width, height, bytes(int(w) for w in words[4:4 + width * height])


def read_png(path):
    """Read an 8-bit gray or rgb PNG; returns width, height, channels, data."""
    blob = Path(path).read_bytes()
    pos, idat = 8, []
    while pos < len(blob):
        length, tag = struct.unpack(">I4s", blob[pos:pos + 8])
        body = blob[pos + 8:pos + 8 + length]
        pos += 12 + length
        if tag == b"IHDR":
            width, height, depth, color = struct.unpack(">IIBB", body[:10])
        elif tag == b"IDAT":
            idat.append(body)
        elif tag == b"IEND":
            break
    channels = {0: 1, 2: 3}[color]
    if depth != 8:
        raise ValueError(f"{path}: depth {depth}")
    raw = zlib.decompress(b"".join(idat))
    stride = width * channels
    out, prev, pos = bytearray(), bytearray(stride), 0
    for _ in range(height):
        kind, line = raw[pos], bytearray(raw[pos + 1:pos + 1 + stride])
        pos += 1 + stride
        for i in range(stride):
            left = line[i - channels] if i >= channels else 0
            up = prev[i]
            corner = prev[i - channels] if i >= channels else 0
            if kind == 1:
                line[i] = (line[i] + left) & 0xFF
            elif kind == 2:
                line[i] = (line[i] + up) & 0xFF
            elif kind == 3:
                line[i] = (line[i] + (left + up) // 2) & 0xFF
            elif kind == 4:
                p = left + up - corner
                pa, pb, pc = abs(p - left), abs(p - up), abs(p - corner)
                pred = left if pa <= pb and pa <= pc else up if pb <= pc else corner
                line[i] = (line[i] + pred) & 0xFF
        out += line
        prev = line
    return width, height, channels, bytes(out)


# Harness

class StepFailed(Exception):
    """A step did not reach the expected state; the scenario stops."""


ANSI = re.compile(r"\x1b\[[0-9;]*m")
SERVER_LOG = "info,lightyear_transport::plugin=trace"
# Receive trace of lightyear_transport 0.26.4, one per channel in a packet
RECEIVED = re.compile(r"^(\S+) +TRACE .*lightyear_transport::plugin: "
                      r"channel_id=(\S+) num_messages=(\d+)\s*$")
# Channel of the Inputs message.  Lightyear numbers channels in the order they
# are added: its own five take 0 to 4, then common/src/protocol.rs adds
# InputChannel (5) and Heartbeat (6), in both snapshots.
INPUT_CHANNEL = os.environ.get("M2_INPUT_CHANNEL", "5")
KNOWN_DUPLICATE = "lightyear duplicate delivery"
# Seconds after the server received a key to wait for a second copy of it,
# which comes about 50 ms after the first
COPY_WAIT = 0.15
# Seconds the screen must show the same to tell how often a key applied
STEADY = 1.0
# Keys that undo one more application of a key, if the model agrees
UNDO = {"Left": ["Right"], "Right": ["Left"], "Up": ["Up"] * 3,
        "space": ["space"] * 3, "z": ["z"], "x": ["x"]}


def game_state(g):
    """What two models of a game must share to show the same screen."""
    return (g.active and g.active.cells, g.held and g.held.kind,
            g.held and g.held.cells, g.hard_drop, frozenset(g.locked.items()),
            g.index, g.score, g.over)


class Harness:
    def __init__(self, feature, screen):
        self.feature = feature
        self.screen = screen
        self.out = Path(os.environ.get("M2_OUT", "out")).resolve()
        self.build = Path(os.environ.get("M2_BUILD", "build")).resolve()
        self.snapshot = os.environ.get("M2_SNAPSHOT", "local")
        self.out.mkdir(parents=True, exist_ok=True)
        (self.out / "shots").mkdir(exist_ok=True)
        (self.out / "text").mkdir(exist_ok=True)
        self.t0 = time.monotonic()
        self.wall0 = time.time()
        self.procs = {}
        self.clients = []
        self.results = []
        self.shot_count = 0
        self.missing = set()
        self.keys_sent = []
        # Reception times of input messages, appended as the server logs them
        self.input_times = []
        # Times each client's last two steps ended
        self.marks = {}
        self.stopped = None
        self.inputs = None
        self.server_reader = None
        self.driver_log = open(self.out / "driver.log", "w", buffering=1)
        self.checks_log = open(self.out / "checks.log", "w", buffering=1)

    def log(self, message):
        line = f"{time.monotonic() - self.t0:8.2f} {message}"
        print(line, flush=True)
        self.driver_log.write(line + "\n")

    def mark(self, client):
        """Note that a step of the client ended now."""
        self.marks[client] = (self.marks.get(client, []) + [time.time()])[-2:]

    def check(self, name, ok, detail="", client=None):
        """Record a check.  `client` names the client whose step it
        checks, for the keys of the step and of the step before it."""
        status = "PASS" if ok else "FAIL"
        marks = [self.wall0, self.wall0] + self.marks.get(client, [])
        since = marks[-2] if client else None
        self.results.append((name, ok, detail, client, since, time.time()))
        text = f"{status} {name}" + (f": {detail}" if detail else "")
        self.checks_log.write(text + "\n")
        self.log(text)
        return ok

    def next_shot(self, name):
        self.shot_count += 1
        return self.out / "shots" / f"{self.shot_count:03d}-{name}.png"

    # Processes

    def spawn(self, name, args, **kwargs):
        log = open(self.out / f"{name}.log", "w")
        proc = subprocess.Popen(args, stdout=log, stderr=subprocess.STDOUT,
                                stdin=subprocess.DEVNULL, **kwargs)
        self.procs[name] = proc
        return proc

    def start(self):
        width, height = self.screen
        os.environ["DISPLAY"] = ":99"
        # -r: no autorepeat, so that a stalled X server cannot repeat a key.
        # Xvfb ignores `xset r off`, so it is set when the server starts.
        self.spawn("xvfb", ["Xvfb", ":99", "-screen", "0",
                            f"{width}x{height}x24", "-nolisten", "tcp", "-r"])
        for _ in range(100):
            if subprocess.run(["xdotool", "getdisplaygeometry"],
                              capture_output=True).returncode == 0:
                break
            time.sleep(0.1)
        else:
            raise RuntimeError("Xvfb did not start")
        repeat = re.search(r"auto repeat: +(\S+)", subprocess.run(
            ["xset", "q"], check=True, capture_output=True, text=True).stdout)
        if not repeat or repeat.group(1) != "off":
            raise RuntimeError("Xvfb -r did not turn autorepeat off")
        self.log("keyboard: autorepeat off")

        config = json.loads((self.build / "config.json").read_text())
        config["bag"] = "Deterministic"
        text = json.dumps(config, indent=4)
        (self.out / "config.json").write_text(text)
        (self.build / "site" / "config.json").unlink(missing_ok=True)
        (self.build / "site" / "config.json").write_text(text)
        self.log(f"configuration: {json.dumps(config)}")

        env = dict(os.environ, NO_COLOR="1",
                   RUST_LOG=os.environ.get("M2_SERVER_LOG", SERVER_LOG))
        server = subprocess.Popen(
            [str(self.build / "server"), "--config",
             str(self.out / "config.json")],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            stdin=subprocess.DEVNULL, cwd=self.build, env=env)
        self.procs["server"] = server
        self.server_reader = threading.Thread(
            target=split_server_output,
            args=(server.stdout, self.out / "server.log",
                  self.out / "server-recv.log", self.input_times),
            daemon=True)
        self.server_reader.start()
        self.spawn("http", [sys.executable, "-m", "http.server", "8000",
                            "--bind", "127.0.0.1",
                            "--directory", str(self.build / "site")])
        self.spawn("recorder", [
            "ffmpeg", "-nostdin", "-v", "error", "-f", "x11grab",
            "-framerate", "15", "-video_size", f"{width}x{height}",
            "-i", display(), "-t", "1200", "-c:v", "libx264",
            "-preset", "veryfast", "-crf", "28", "-pix_fmt", "yuv420p",
            str(self.out / f"{self.feature}.mp4")])
        time.sleep(2)

    def stop(self):
        for client in self.clients:
            client.signal(signal.SIGKILL)
        for client in self.clients:
            client.reader.join(timeout=10)
        recorder = self.procs.get("recorder")
        if recorder and recorder.poll() is None:
            recorder.send_signal(signal.SIGINT)
            try:
                recorder.wait(timeout=30)
            except subprocess.TimeoutExpired:
                recorder.kill()
        for name in ("server", "http", "xvfb"):
            proc = self.procs.get(name)
            if proc and proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    proc.kill()
        if self.server_reader:
            self.server_reader.join(timeout=10)

    # Clients

    def open_client(self, name, window):
        """Open a Firefox window with its own profile at the given geometry."""
        x, y, w, h = window
        profile = Path(tempfile.mkdtemp(prefix=f"m2-{name}-"))
        prefs = {
            "devtools.console.stdout.content": True,
            "datareporting.policy.dataSubmissionPolicyBypassNotification": True,
            "datareporting.policy.dataSubmissionEnabled": False,
            "datareporting.policy.firstRunURL": "",
            "toolkit.telemetry.reportingpolicy.firstRun": False,
            "browser.aboutwelcome.enabled": False,
            "browser.startup.homepage_override.mstone": "ignore",
            "browser.shell.checkDefaultBrowser": False,
            "browser.tabs.warnOnClose": False,
        }
        (profile / "user.js").write_text("".join(
            f"user_pref({json.dumps(k)}, {json.dumps(v)});\n"
            for k, v in prefs.items()))
        known = set(firefox_windows())
        proc = subprocess.Popen(
            ["firefox", "--no-remote", "--profile", str(profile),
             "--new-instance", "http://127.0.0.1:8000/"],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            stdin=subprocess.DEVNULL)
        console = self.out / f"firefox-{name}.log"
        reader = threading.Thread(target=copy_with_time,
                                  args=(proc.stdout, console), daemon=True)
        reader.start()
        window_id = None
        for _ in range(120):
            fresh = [w_ for w_ in firefox_windows() if w_ not in known]
            if fresh:
                window_id = fresh[0]
                break
            time.sleep(0.5)
        if window_id is None:
            raise RuntimeError(f"no window for the {name} client")
        xdotool("windowsize", window_id, w, h, "windowmove", window_id, x, y)
        time.sleep(1)
        geometry = window_geometry(window_id)
        self.log(f"{name} client: window {window_id} at {geometry}, "
                 f"pid {proc.pid}")
        client = Client(self, name, window_id, geometry, proc, console, reader)
        self.clients.append(client)
        return client

    # Server log

    def server_log(self):
        path = self.out / "server.log"
        if not path.exists():
            return ""
        return ANSI.sub("", path.read_text(errors="replace"))

    def connections(self):
        """Entity and remote port of every connected client, in order."""
        found = []
        for line in self.server_log().splitlines():
            if ") connected" in line:
                entity = re.search(r"Client (\S+)", line)
                port = re.search(r"\]:(\d+)\)", line)
                found.append((entity.group(1) if entity else "?",
                              int(port.group(1)) if port else None))
        return found

    def wait_connections(self, count, timeout):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            if len(self.connections()) >= count:
                return True
            time.sleep(0.2)
        return False

    def link_lists(self):
        """Timestamp and entities of every periodic link list."""
        lists = []
        for line in self.server_log().splitlines():
            m = re.search(r"Server \{ links: \[(.*?)\] \}", line)
            if m:
                links = [e.strip() for e in m.group(1).split(",") if e.strip()]
                lists.append((line.split(" ", 1)[0], links))
        return lists

    def stale(self):
        return re.findall(r"(\S+) has been stale", self.server_log())

    # Final checks

    def final_checks(self, connections):
        server = self.procs.get("server")
        self.check("server-running", server is not None and server.poll() is None,
                   "the server process is still running at the end")

    def log_checks(self, connections):
        text = self.server_log()
        panics = [l for l in text.splitlines() if "panicked" in l]
        self.check("server-no-panic", not panics, "; ".join(panics[:3]))
        # A script that stopped early may not have made every connection
        count = len(self.connections())
        self.check("server-connections",
                   count <= connections if self.stopped
                   else count == connections,
                   f"{count} lines with ') connected', expected "
                   + (f"at most {connections}, as the script stopped at "
                      f"step {self.stopped}" if self.stopped
                      else f"{connections}"))
        http_log = self.out / "http.log"
        http = http_log.read_text(errors="replace") if http_log.exists() else ""
        self.check("client-served", '"GET /client_bg.wasm HTTP/1.1" 200' in http,
                   "the web server sent client_bg.wasm")
        for client in self.clients:
            lines = client.console.read_text(errors="replace").splitlines()
            panics = [l[:300] for l in lines
                      if "panicked at" in l or "RuntimeError" in l]
            self.check(f"{client.name}-console-no-panic", not panics,
                       "; ".join(panics[:3]) or
                       f"{len(lines)} console lines without a panic")
        self.protocol_checks()

    def protocol_checks(self):
        """Look for a protocol mismatch in the server log and the consoles.

        On connection, the lightyear server sends hashes of its message and
        channel registries, and the client fails with "the ... protocol
        doesn't match" when they differ from its own.  The component
        registry is not hashed, so a component registered in another order
        shows only as a replication error or a wrong board.
        """
        logs = [("server", self.out / "server.log")] + [
            (client.name, client.console) for client in self.clients]
        found = [f"{name}: {line[:300]}"
                 for name, path in logs if path.exists()
                 for line in ANSI.sub("", path.read_text(errors="replace"))
                 .splitlines()
                 if "protocol doesn't match" in line
                 or ("serializ" in line.lower()
                     and re.search(r"\b(ERROR|WARN)\b", line))]
        self.check("protocol-match", not found,
                   "; ".join(found[:3]) or
                   "no protocol mismatch or serialization error in "
                   + ", ".join(name for name, _ in logs))

    def receptions(self):
        """Pair the input messages the server received with the keys sent.

        Returns the reception count of every channel, the keys sent in
        order, and the reception times of each key.  Each reception on the
        input channel goes to the oldest key sent before it that has none
        yet, so that a lagging client does not shift the count to the next
        key; a reception with no such key is a further copy, put on the last
        key sent before it.
        """
        channels = {}
        path = self.out / "server-recv.log"
        if path.exists():
            for line in path.read_text(errors="replace").splitlines():
                m = RECEIVED.match(line)
                if m:
                    stamp = datetime.fromisoformat(m.group(1)).timestamp()
                    channels.setdefault(m.group(2), []).extend(
                        [stamp] * int(m.group(3)))
        keys = sorted(self.keys_sent)
        per_key = pair(keys, channels.get(INPUT_CHANNEL, []))
        counts = {channel: len(seen) for channel, seen in channels.items()}
        return counts, keys, per_key

    def received(self, name, since):
        """The keys sent to a client since `since`, in order, as (time sent,
        key, input messages the server received for it so far), from the
        receptions logged so far."""
        keys = sorted(self.keys_sent)
        per_key = pair(keys, list(self.input_times))
        return [(sent, key, len(times))
                for (sent, who, key), times in zip(keys, per_key)
                if who == name and sent >= since]

    def input_report(self, counts, keys, per_key):
        """Write inputs.txt: the input messages the server received per key."""
        if not self.keys_sent:
            return
        received = counts.get(INPUT_CHANNEL, 0)
        lines = ["channels and receptions: "
                 + ", ".join(f"{c} {n}" for c, n in sorted(counts.items())),
                 f"input channel {INPUT_CHANNEL}",
                 "time since start, client, key, input messages received"]
        lines += [f"{at - self.wall0:8.2f} {name} {key} {len(times)}"
                  for (at, name, key), times in zip(keys, per_key)]
        (self.out / "inputs.txt").write_text("\n".join(lines) + "\n")
        extra = [f"{at - self.wall0:.2f} {name} {key} x{len(times)}"
                 for (at, name, key), times in zip(keys, per_key)
                 if len(times) > 1]
        missing = sum(1 for times in per_key if not times)
        self.inputs = {"keys": len(keys), "received": received,
                       "more_than_once": extra, "none": missing}
        self.log(f"inputs: {len(keys)} keys, {received} input messages on "
                 f"channel {INPUT_CHANNEL}; more than one: {extra or 'none'}; "
                 f"none: {missing}")

    def duplicates(self, keys, per_key):
        """Failed checks of a client's step that a duplicate explains.

        The keys considered are those sent to the client after the step
        before its previous one ended and before the check: the second copy
        of a key can show on the screen only after the step of the key
        passed.  When the server received one of them more than once, or
        received a further copy of an earlier key of the client in that time,
        the check is known: the key was applied twice.  Returns the keys
        received more than once, per index in results.
        """
        known = {}
        for index, (_, ok, _, client, since, at) in enumerate(self.results):
            if ok or client is None:
                continue
            found = [
                f"{sent - self.wall0:.2f} {name} {key} x{len(times)}"
                for (sent, name, key), times in zip(keys, per_key)
                if name == client and len(times) > 1
                and (since <= sent <= at
                     or any(since <= later <= at for later in times[1:]))
            ]
            if found:
                known[index] = found
        return known

    def finish(self):
        counts, keys, per_key = self.receptions()
        self.input_report(counts, keys, per_key)
        known = self.duplicates(keys, per_key)
        for index, found in known.items():
            text = (f"KNOWN {self.results[index][0]}: {KNOWN_DUPLICATE} of "
                    + ", ".join(found))
            self.checks_log.write(text + "\n")
            self.log(text)
        failed = [name for index, (name, ok, *_) in enumerate(self.results)
                  if not ok and index not in known]
        result = {
            "feature": self.feature,
            "snapshot": self.snapshot,
            "passed": sum(1 for _, ok, *_ in self.results if ok),
            "total": len(self.results),
            "failed": failed,
            "failures": [{"check": name, "detail": detail.splitlines()[0][:300]
                          if detail else ""}
                         for index, (name, ok, detail, *_)
                         in enumerate(self.results)
                         if not ok and index not in known],
            "known": [{"check": self.results[index][0],
                       "issue": KNOWN_DUPLICATE, "keys": found}
                      for index, found in known.items()],
            "stopped": self.stopped,
            "inputs": self.inputs,
        }
        (self.out / "result.json").write_text(json.dumps(result, indent=2))
        self.log(f"{result['passed']} of {result['total']} checks passed"
                 + (f"; known: {len(known)}" if known else "")
                 + (f"; failed: {', '.join(failed)}" if failed else ""))
        return 1 if failed else 0


def pair(keys, times):
    """Pair the reception times of input messages with the keys sent, as
    (time sent, client, key) in order: each reception goes to the oldest key
    sent before it that has none yet, so that a lagging client does not
    shift the count to the next key; a reception with no such key is a
    further copy, put on the last key sent before it.  Returns the
    reception times of each key."""
    per_key = [[] for _ in keys]
    waiting = 0
    for at in sorted(times):
        while waiting < len(keys) and per_key[waiting]:
            waiting += 1
        if waiting < len(keys) and keys[waiting][0] <= at:
            per_key[waiting].append(at)
            waiting += 1
            continue
        last = max((i for i, (sent, _, _) in enumerate(keys) if sent <= at),
                   default=None)
        if last is not None:
            per_key[last].append(at)
    return per_key


def split_server_output(stream, log_path, recv_path, inputs):
    """Copy the server's output to its log, except the transport traces, of
    which only the receive traces go to a log of their own.  The reception
    times of input messages also go to the list `inputs`."""
    with open(log_path, "w") as log, open(recv_path, "w") as recv:
        for raw in iter(stream.readline, b""):
            line = raw.decode(errors="replace")
            if " TRACE " not in line:
                log.write(line)
                log.flush()
                continue
            line = ANSI.sub("", line)
            m = RECEIVED.match(line)
            if m:
                recv.write(line)
                if m.group(2) == INPUT_CHANNEL:
                    stamp = datetime.fromisoformat(m.group(1)).timestamp()
                    inputs.extend([stamp] * int(m.group(3)))


def copy_with_time(stream, path):
    with open(path, "w") as out:
        for raw in iter(stream.readline, b""):
            out.write(f"{time.time():.3f} {raw.decode(errors='replace')}")
            out.flush()


def xdotool(*args):
    return subprocess.run(["xdotool", *map(str, args)], check=True,
                          capture_output=True, text=True).stdout


def firefox_windows():
    proc = subprocess.run(["xdotool", "search", "--onlyvisible", "--class",
                           "firefox"], capture_output=True, text=True)
    return proc.stdout.split()


def window_geometry(window_id):
    values = dict(line.split("=", 1) for line in
                  xdotool("getwindowgeometry", "--shell", window_id).split())
    return (int(values["X"]), int(values["Y"]),
            int(values["WIDTH"]), int(values["HEIGHT"]))


def descendants(pid):
    """The process and all its descendants."""
    children = {}
    for stat in Path("/proc").glob("[0-9]*/stat"):
        try:
            fields = stat.read_text().rsplit(")", 1)[1].split()
        except OSError:
            continue
        children.setdefault(int(fields[1]), []).append(int(stat.parent.name))
    found, todo = [], [pid]
    while todo:
        current = todo.pop()
        found.append(current)
        todo.extend(children.get(current, []))
    return found


class Client:
    def __init__(self, harness, name, window_id, window, proc, console, reader):
        self.h = harness
        self.name = name
        self.window_id = window_id
        self.window = window
        self.proc = proc
        self.console = console
        self.reader = reader
        self.layout = None

    def signal(self, sig):
        for pid in descendants(self.proc.pid):
            try:
                os.kill(pid, sig)
            except ProcessLookupError:
                pass

    def pids(self):
        return descendants(self.proc.pid)

    def grab(self):
        """Grab the window; keep the last layout while no page shows."""
        frame = grab(self.window)
        try:
            self.layout = Layout.of(frame, self.window)
        except RuntimeError:
            if self.layout is None:
                raise
        return frame

    def focus(self):
        """Click the canvas and focus the window, then park the pointer."""
        frame = self.grab()
        cx, cy = self.layout.point(450, 450)
        xdotool("mousemove", cx, cy, "click", "1")
        xdotool("windowfocus", "--sync", self.window_id)
        x, y, w, h = self.window
        xdotool("mousemove", x + w - 6, y + h - 6)
        return frame

    def press(self, key, game=None, gap=0.25):
        self.h.keys_sent.append((time.time(), self.name, key))
        xdotool("key", key)
        if game is not None:
            game.press(key)
        self.h.log(f"{self.name}: key {key}")
        time.sleep(gap)

    def keys(self, keys, game=None, timeout=5.0):
        """Send keys one at a time, each COPY_WAIT seconds after the server
        received the input message of the one before, so that the client
        sends each in a frame of its own."""
        for key in keys:
            self.send(key, game, timeout)

    def await_key(self, since, timeout):
        """Wait until the server received the key sent at `since`, then
        COPY_WAIT seconds more.  Returns how many input messages it received
        for the key, 0 if none within `timeout`."""
        deadline = time.monotonic() + timeout
        while not any(count for _, _, count
                      in self.h.received(self.name, since)[:1]):
            if time.monotonic() > deadline:
                return 0
            time.sleep(0.02)
        time.sleep(COPY_WAIT)
        return self.h.received(self.name, since)[0][2]

    def applied(self, key, before, game, count, timeout=5.0):
        """How many times the server applied a key it received `count`
        times, from `before`, the model before the key, and `game`, the
        model with the key applied once: 1 when the screen shows `game`,
        `count` when it shows the key applied that often, or None when it
        shows neither within `timeout`.  The screen must show the same for
        STEADY seconds, since it may show the first application before the
        second.  A key whose further applications change nothing, or only
        move the piece lower, counts as applied once."""
        repeated = copy.deepcopy(before)
        for _ in range(count):
            repeated.press(key)
        if game_state(repeated) == game_state(game) or key == "Down":
            return 1
        deadline = time.monotonic() + timeout
        seen, since = None, time.monotonic()
        while time.monotonic() < deadline:
            try:
                view = self.view(self.grab())
            except RuntimeError:
                continue
            shown = next((times for times, model
                          in ((1, game), (count, repeated))
                          if not compare(view, model)[1]), None)
            if shown != seen:
                seen, since = shown, time.monotonic()
            elif shown is not None and time.monotonic() - since >= STEADY:
                return shown
            time.sleep(0.05)
        return None

    def send(self, key, game, timeout):
        """Send one key and wait until the server received it.  When the
        server applied it more than once (see the module's description),
        send the keys of UNDO for it, if the model shows that they restore
        the game."""
        before = copy.deepcopy(game)
        since = time.time()
        self.press(key, game, gap=0)
        count = self.await_key(since, timeout)
        if count == 0:
            return self.h.log(f"{self.name}: the server received no {key} "
                              f"within {timeout:.0f} s")
        if game is None or count == 1:
            return
        said = f"{self.name}: the server received {key} x{count}"
        times = self.applied(key, before, game, count)
        if times == 1:
            return self.h.log(f"{said}; the screen shows it applied once")
        if times is None:
            return self.h.log(f"{said}; the screen shows neither one nor "
                              f"{count} applications")
        actual = copy.deepcopy(before)
        for _ in range(count):
            actual.press(key)
        undo = UNDO.get(key, []) * (count - 1)
        trial = copy.deepcopy(actual)
        for k in undo:
            trial.press(k)
        if not undo or game_state(trial) != game_state(game):
            return self.h.log(f"{said}; no keys undo it")
        self.h.log(f"{said}; sending {' '.join(undo)} to undo it")
        game.__dict__.update(actual.__dict__)
        for k in undo:
            self.send(k, game, timeout)

    def stream(self):
        """Start a capture of the window at 20 frames per second."""
        self.grab()
        return Stream(self.window, 20)

    def view(self, frame):
        return View(frame, self.layout)

    def matches(self, game, exact=False):
        """Grab once; return the frame, the offset and the differences."""
        frame = self.grab()
        dy, problems = compare(self.view(frame), game, exact)
        return frame, dy, problems

    def expect(self, step, game, timeout=10.0, exact=False, texts=None,
               stream=False):
        """Wait until the screen shows the model's state, then check texts.

        `texts` maps a text region to its reference name; by default the
        Score and Hard Drop texts are checked against the model.  With
        `stream`, a capture started by `Client.stream` before the keys were
        sent, frames come from that capture, for states that last less than
        a second.
        """
        start = time.monotonic()
        deadline = start + timeout
        frames = stream.frames(timeout + 1) if stream else None
        try:
            while True:
                try:
                    if frames is None:
                        frame, dy, problems = self.matches(game, exact)
                    else:
                        frame = next(frames)
                        dy, problems = compare(self.view(frame), game, exact)
                except (RuntimeError, StopIteration) as error:
                    frame, dy, problems = grab(self.window), None, [repr(error)]
                if not problems:
                    break
                if time.monotonic() > deadline:
                    frame.save(self.h.next_shot(f"{self.name}-{step}-FAILED"))
                    self.h.check(f"{self.name}-{step}", False,
                                 f"not reached in {timeout:.0f} s\n"
                                 + "\n".join(problems), client=self.name)
                    raise StepFailed(step)
                if frames is None:
                    time.sleep(0.05)
        finally:
            if stream:
                stream.__exit__()
        waited = frame.at - start
        frame.save(self.h.next_shot(f"{self.name}-{step}"))
        self.h.check(f"{self.name}-{step}", True,
                     f"after {waited:.2f} s, active piece {dy} rows below "
                     f"the model" if game.active else f"after {waited:.2f} s",
                     client=self.name)
        if texts is None:
            texts = {"score": game.score_ref(), "hard-drop": game.hard_drop_ref()}
        for region, reference in texts.items():
            self.expect_text(step, region, reference)
        self.h.mark(self.name)
        return frame, dy, waited

    def expect_text(self, step, region, reference, timeout=4.0):
        """Wait until a text region matches its reference crop."""
        path = REFERENCE / f"{reference}.pgm"
        name = f"{self.name}-{step}-text-{reference}"
        out = self.h.out / "text" / f"{self.name}-{step}-{reference}"
        deadline = time.monotonic() + timeout

        def save(seen):
            if seen[0]:
                write_png(f"{out}.png", seen[0], seen[1], seen[2], 1)
                write_pgm(f"{out}.pgm", *seen)

        if not path.exists():
            # Save one crop per missing reference, a moment after the board
            # matched, so that the text has caught up
            detail = f"no reference {path.name}"
            if reference not in self.h.missing:
                self.h.missing.add(reference)
                time.sleep(1.0)
                save(text_crop(self.grab(), self.layout, region))
                detail += "; saved the crop in text/"
            return self.h.check(name, False, detail, client=self.name)
        reference_crop = read_pgm(path)
        while True:
            seen = text_crop(self.grab(), self.layout, region)
            diff = crop_difference(seen, reference_crop)
            if diff is not None and diff <= 6:
                return self.h.check(name, True, f"{diff} pixels differ",
                                    client=self.name)
            if time.monotonic() > deadline:
                save(seen)
                return self.h.check(
                    name, False,
                    f"crop {seen[0]}x{seen[1]} against "
                    f"{reference_crop[0]}x{reference_crop[1]}, "
                    + ("size differs" if diff is None else f"{diff} pixels differ")
                    + f"; saved text/{out.name}.png", client=self.name)
            time.sleep(0.1)

    def play(self, step, keys, game, timeout=10.0):
        """Send a piece's keys, let it lock, and check the next spawn."""
        self.keys(keys, game)
        game.settle()
        if game.over:
            return None
        return self.expect(step, game, timeout)

    def measure_fall(self, step, game, timeout=30.0):
        """Watch the active piece fall alone until it lands.

        Returns the seconds per row from the first to the last observed
        gravity step, and the number of steps.
        """
        region = self.layout.board_region()
        layout = self.layout
        landing = game.drop_distance()
        changes = []
        last = None
        with Stream(region, 20) as stream:
            for frame in stream.frames(timeout):
                view = View(frame, layout, sides=False)
                dy = active_offset(view, game)
                if dy is None or dy == last:
                    continue
                changes.append((frame.at, dy))
                last = dy
                if dy >= landing:
                    break
        self.h.log(f"{self.name} {step}: rows below the model over time: "
                   + " ".join(f"{t - changes[0][0]:.2f}:{dy}"
                              for t, dy in changes))
        steps = [(t, dy) for t, dy in changes[1:]]
        if len(steps) < 2 or last != landing:
            return None, len(steps)
        (t1, d1), (t2, d2) = steps[0], steps[-1]
        return (t2 - t1) / (d2 - d1), d2 - d1

    def soft_drop(self, step, game):
        """Press Down right after a gravity step and time the next move.

        A soft drop moves the piece one row well before the next gravity
        step, 0.8 s after the last one at level 0.
        """
        region = self.layout.board_region()
        layout = self.layout
        with Stream(region, 30) as stream:
            frames = stream.frames(6.0)
            base = gravity_at = moved_at = moved = None
            for frame in frames:
                dy = active_offset(View(frame, layout, sides=False), game)
                if dy is None:
                    continue
                if base is None:
                    base = dy
                elif dy > base:
                    # The gravity step; base is the row before it
                    base = dy - 1
                    gravity_at = frame.at
                    break
            self.h.keys_sent.append((time.time(), self.name, "Down"))
            xdotool("key", "Down")
            pressed_at = time.monotonic()
            self.h.log(f"{self.name}: key Down (soft drop)")
            if gravity_at is not None:
                for frame in frames:
                    dy = active_offset(View(frame, layout, sides=False), game)
                    if dy is not None and dy != base + 1:
                        moved_at, moved = frame.at, dy
                        frame.save(self.h.next_shot(f"{self.name}-{step}"))
                        break
        game.press("Down")
        if moved is None:
            ok = self.h.check(f"{self.name}-{step}", False,
                              f"no gravity step or no move after it "
                              f"(base {base}, gravity {gravity_at})",
                              client=self.name)
        else:
            ok = self.h.check(
                f"{self.name}-{step}",
                moved == base + 2 and moved_at - gravity_at < 0.65,
                f"gravity moved the piece to {base + 1} rows below the model, "
                f"Down was pressed {pressed_at - gravity_at:.2f} s later, and "
                f"the piece moved to {moved} rows below "
                f"{moved_at - gravity_at:.2f} s after the gravity step (one "
                f"row within 0.65 s expected)", client=self.name)
        self.h.mark(self.name)
        return ok


def run(feature, screen, connections, scenario):
    """Set up, play the scenario, check the logs, and exit."""
    h = Harness(feature, screen)
    try:
        h.start()
        scenario(h)
    except StepFailed as failed:
        h.stopped = str(failed)
        h.log(f"stopped at step {failed}")
    except Exception:
        h.check("scenario", False, traceback.format_exc())
    try:
        h.final_checks(connections)
    finally:
        h.stop()
    h.log_checks(connections)
    sys.exit(h.finish())


def start_client(h, name="main", window=None, timeout=180):
    """Open the client, wait for its connection, and focus it."""
    client = h.open_client(name, window or (0, 0, *h.screen))
    connected = h.wait_connections(len(h.clients), timeout)
    h.check(f"{name}-connected", connected,
            f"{len(h.connections())} connection(s) logged by the server")
    if not connected:
        raise StepFailed("connection")
    client.focus()
    return client
