#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Three clients against one server, after multi-client.sh of
milestone-2/2026-12-10-multi-client, without its diagnostic patch.

    multi-client.py kill|stop

Three Firefox windows side by side play their own games: the left one with
soft drops, the middle one with hard drop on, and the right one with holds.
Each is checked against its own model after every piece, so a key that
reached the wrong game would show.  After three pieces each, the middle
browser is killed (SIGKILL closes its socket) or stopped (SIGSTOP freezes it
with the socket open).  The server must drop exactly the middle client's
link, log one stale disconnect for it, and the other two must play on.

Gravity runs in every game while the script serves the others, and a piece
nobody moves locks in the spawn columns.  Enough of those top the game out,
and the server then drops the client's link and the browser reconnects into
a fresh game.  The script therefore moves every piece it can reach off the
spawn columns: a client gets its next plan entry when gravity leaves time
for every key of it, and otherwise, or once it has played its entries, a
filler that moves the piece three columns to the side with more room.  A
piece that gravity locks before the script reaches it is added to the model.

With three browsers rendering in software, a client draws 2 to 9 frames per
second.  It sends the keys pressed in one frame as one set, so two presses of
the same key in one frame would count once.  The script therefore sends a key
that moves, rotates or holds the piece only after the screen shows the effect
of the previous one, and times these waits to judge how long a turn takes.
"""

import copy
import math
import re
import signal
import subprocess
import sys
import time

from m2 import Game, Piece, StepFailed, compare, run

WINDOWS = {
    "left": (0, 0, 950, 1060),
    "middle": (960, 0, 950, 1060),
    "right": (1920, 0, 950, 1060),
}
# Short entries that move the pieces off the spawn columns
PLANS = {
    "left": [
        "Left Left Left Down",
        "Right Right Right Down",
        "Up Left Left Left Down",
        "Up Right Right Right Down",
        "Left Left Left Down",
        "Right Right Right Down",
    ],
    "middle": [
        "z Up Right Right Right Down",
        "Left Left Left Down",
        "Up Up Right Right Right Down",
    ],
    "right": [
        "x Right Right Right Down",
        "Up Left Left Left Down",
        "x Left Left Left Down",
        "Right Right Right Down",
        "x Up Right Right Right Down",
        "Left Left Left Down",
    ],
}
# Fillers end with Down so that the script waits for every move to show
FILLERS = ("Left Left Left Down", "Right Right Right Down")

# Gravity at level 0, which these games never leave
ROW_SECONDS = 48 / 60
# Pieces gravity alone may lock between two looks at a client
GRAVITY_LOCKS = 6
# Rows a piece must still be able to fall when a state is checked
CHECK_ROOM = 3
# Seconds from sending a key to the server applying it, at worst
KEY_LAG = 0.5
# Seconds a key takes when the script does not wait for its effect
KEY_SECONDS = 0.35
# Seconds between two looks for keys the server received twice
REDO_EVERY = 0.5
# Rows a plan entry must leave to spare, for keys slower than the estimate
PLAN_MARGIN = 1
# Pieces in a row a client may get a filler while its plan entry waits
MAX_PASSED = 4


class Pace:
    """How long the start of a turn and a key the script waits on took
    lately; the estimates allow a fifth more than the slowest of the last
    five.  The first samples are what three browsers that just started
    take."""

    def __init__(self):
        self.samples = {"start": [1.5], "key": [1.25]}

    def note(self, kind, seconds):
        self.samples[kind] = (self.samples[kind] + [seconds])[-5:]

    def estimate(self, kind):
        return 1.2 * max(self.samples[kind])


def gravity_states(g):
    """The model, then the model after gravity alone locks 1, 2, ... pieces."""
    states = [g]
    while len(states) <= GRAVITY_LOCKS and states[-1].active is not None:
        states.append(copy.deepcopy(states[-1]))
        states[-1].settle()
    return states


def find(c, g):
    """Grab once and return (locks, state, dy) for the first gravity state
    on screen, or None.  `dy` is how many rows the active piece is below
    the model's."""
    try:
        view = c.view(c.grab())
    except RuntimeError:
        return None
    for locks, state in enumerate(gravity_states(g)):
        dy, problems = compare(view, state)
        if not problems:
            return locks, state, dy or 0
    return None


def changes_piece(g, key):
    """Whether the key visibly moves, rotates or holds the active piece."""
    if key not in ("Left", "Right", "Up", "space", "x") or g.active is None:
        return False
    after = copy.deepcopy(g)
    after.press(key)
    return (after.active.cells != g.active.cells
            or (after.held and after.held.kind) != (g.held and g.held.kind))


def attempt(g, key):
    """The piece a key would produce, whether or not it fits."""
    piece = g.active
    if key in ("Left", "Right"):
        return piece.shifted(-1 if key == "Left" else 1, 0)
    if key in ("Up", "space"):
        return piece.rotated()
    # Hold: the incoming piece at the outgoing one's center, before any kick
    incoming = g.held or Piece.canonical(g.peek()).in_side_window()
    (out_x, out_y), (in_x, in_y) = piece.center_cell(), incoming.center_cell()
    return incoming.shifted(out_x - in_x, out_y - in_y)


def same_below(before, after, key, depth):
    """Whether the key acts on the piece at every depth from 0 to `depth`
    rows below the model as it does on the model's piece.  A move or
    rotation applies where the result fits, so it must fit at every depth
    or at none; a rotation of the O piece changes nothing and fits."""
    lowered = range(depth + 1)
    if key in ("Left", "Right", "Up", "space"):
        tried = attempt(before, key)
        fits = before.fits(tried)
        return all(before.fits(tried.shifted(0, -r)) == fits for r in lowered)
    if key == "x":
        # Only a hold that needs no kick acts the same at every depth
        tried = attempt(before, key)
        return all(before.fits(tried.shifted(0, -r)) for r in lowered)
    if key == "Down" and not before.hard_drop:
        return before.fits(before.active.shifted(0, -depth - 1))
    return True


def slack(g, dy, keys, pace):
    """Rows to spare if the keys go now to a piece `dy` rows below the
    model's: the least, over the keys, of how much further the piece could
    still fall when the server applies the key, at the worst gravity phase.
    Negative when gravity could lock the piece before a key, or when a key
    could act differently at the piece's height than on the model."""
    model = copy.deepcopy(g)
    seconds = pace.estimate("start")
    least = math.inf
    for index, key in enumerate(keys, 1):
        if model.active is None:
            return -1
        depth = dy + math.floor((seconds + KEY_LAG) / ROW_SECONDS) + 1
        least = min(least, model.drop_distance() - depth)
        if least < 0:
            return least
        checked = changes_piece(model, key) and index < len(keys)
        before = copy.deepcopy(model)
        model.press(key)
        if not same_below(before, model, key, depth):
            return -1
        seconds += pace.estimate("key") if checked else KEY_SECONDS
    return least


def landing_room(g, keys):
    """Rows the piece falls after the keys, a measure of the side's room."""
    model = copy.deepcopy(g)
    for key in keys:
        model.press(key)
    return model.drop_distance() if model.active else -1


def redo(h, c, g, since, applied, step, only=None):
    """Apply again, on the model, every key sent to the client since `since`
    whose input message the server received twice, which the server then
    applied twice (see m2.py).  The second copy arrives about 50 ms after the
    first, before the script sends the next key.  `only` limits the keys
    considered.  Returns whether there was such a key."""
    found = [(at, key) for at, key, count in h.received(c.name, since)
             if count > 1 and (at, key) not in applied
             and (only is None or key in only)]
    for at, key in found:
        applied.add((at, key))
        g.press(key)
        h.log(f"{c.name}: {step}: the server received {key} sent at "
              f"{at - h.wall0:.2f} s twice; the model applies it again")
    return bool(found)


def send_keys(h, c, g, keys, step, pace, timeout=5.0):
    """Send the keys of an entry one at a time.  After a key that moves,
    rotates or holds the piece, wait until the screen shows its effect.  A
    key whose effect does not show fails the step here.  While the script
    waits, it looks every REDO_EVERY seconds for a key the server received
    twice: the model then applies it again and the wait starts over, before
    gravity locks the piece.  A z received twice is applied again after the
    last key."""
    since = time.time()
    applied = set()
    for index, key in enumerate(keys, 1):
        checked = changes_piece(g, key) and index < len(keys)
        pressed = time.monotonic()
        c.press(key, g, gap=0 if checked else KEY_SECONDS)
        if not checked:
            continue
        deadline = pressed + timeout
        look = pressed + REDO_EVERY
        redone = False
        while True:
            _, _, problems = c.matches(g)
            if not problems:
                if not redone:
                    pace.note("key", time.monotonic() - pressed)
                break
            now = time.monotonic()
            if now >= look:
                look = now + REDO_EVERY
                if redo(h, c, g, since, applied, step):
                    redone = True
                    deadline = now + timeout
                    continue
            if now > deadline:
                c.expect(f"{step}-key-{index}-{key}", g, 0, texts={})
            time.sleep(0.05)
    if "z" in keys:
        time.sleep(KEY_LAG)
        redo(h, c, g, since, applied, step, only=("z",))


def sync(h, c, g, step, timeout=60):
    """Find the model state on screen, allowing pieces that gravity locked
    while the client waited for its turn, and check it."""
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        found = find(c, g)
        if found and found[1].drop_distance() - found[2] >= CHECK_ROOM:
            locks, state, _ = found
            h.log(f"{c.name}: {locks} piece(s) locked by gravity alone")
            c.expect(step, state, 1)
            return state
        time.sleep(0.1)
    c.expect(step, g, 0)
    return g


def choices(name, g, dy, plan, finished, pace):
    """What the client could do now, as (slack, kind, keys): its next plan
    entry if gravity leaves time for it with PLAN_MARGIN rows to spare, else
    a filler that gravity leaves time for."""
    if not finished:
        keys = plan.split()
        spare = slack(g, dy, keys, pace)
        if spare >= PLAN_MARGIN:
            return [(spare, "plan", keys)]
    fillers = [(landing_room(g, f.split()), slack(g, dy, f.split(), pace), f)
               for f in FILLERS]
    room, spare, filler = max(fillers)
    return [(spare, "filler", filler.split())] if spare >= 0 else []


def play_all(h, clients, games, plans, first, last, pace, stall=60):
    """Play entries first to last-1 of each client's plan, then check that
    the last piece locked.

    Every round looks at all clients and serves the one with the least time
    to spare: its next plan entry, the check that its last piece locked, or
    a filler for a piece its plan entry no longer fits or after its last
    entry.  A plan entry that waits for more than MAX_PASSED pieces in a row
    fails the step.  Pieces that gravity locks while a client waits are
    added to its model.  The texts are checked at the end only, to keep the
    turns short.
    """
    ends = {name: min(last, len(plans[name])) for name in clients}
    entry = dict.fromkeys(clients, first)
    done = set()
    seen = dict.fromkeys(clients, time.monotonic())
    fillers = dict.fromkeys(clients, 0)
    passed = dict.fromkeys(clients, 0)

    while len(done) < len(clients):
        ready = []
        for name, c in clients.items():
            found = find(c, games[name])
            if found is None:
                if time.monotonic() - seen[name] > stall:
                    fresh = find(c, Game())
                    h.log(f"{name}: the screen matched no state of the model, "
                          f"allowing gravity locks, for {stall} s"
                          + ("; it shows a fresh game" if fresh else ""))
                    c.expect(f"piece-{entry[name] + 1}", games[name], 0)
                continue
            seen[name] = time.monotonic()
            locks, g, dy = found
            if locks:
                h.log(f"{name}: {locks} piece(s) locked by gravity alone")
                games[name] = g
            n = entry[name]
            if name not in done and n == ends[name]:
                if g.drop_distance() - dy >= CHECK_ROOM:
                    ready.append((g.drop_distance() - dy - CHECK_ROOM,
                                  name, "end", None))
                continue
            plan = plans[name][n] if name not in done else None
            ready += [(spare, name, kind, keys) for spare, kind, keys
                      in choices(name, g, dy, plan, name in done, pace)]
        if not ready:
            time.sleep(0.1)
            continue
        spare, name, kind, keys = min(ready)
        c, g, n = clients[name], games[name], entry[name]
        if kind == "end":
            c.expect(f"pieces-to-{n}-locked", g, 1)
            done.add(name)
            continue
        if kind == "plan":
            step = f"piece-{n + 1}"
            entry[name] += 1
            passed[name] = 0
        else:
            fillers[name] += 1
            step = f"filler-{fillers[name]}"
            if name not in done:
                passed[name] += 1
                if passed[name] > MAX_PASSED:
                    h.check(f"{name}-piece-{n + 1}-fits", False,
                            f"plan entry {n + 1} ({plans[name][n]}) did not "
                            f"fit {MAX_PASSED} pieces in a row",
                            client=name)
                    raise StepFailed(f"piece-{n + 1}")
        h.log(f"{name}: {step} ({' '.join(keys)}) goes to {g.active.kind}, "
              f"{spare} row(s) to spare")
        chosen = time.monotonic()
        c.expect(step, g, 1, texts={})
        c.focus()
        pace.note("start", time.monotonic() - chosen)
        send_keys(h, c, g, keys, step, pace)
        g.settle()


def browser_ports(h, clients):
    """Map each client to the local port of its socket to the game server."""
    out = subprocess.run(
        ["ss", "-Htnp", "state", "established", "( dport = :1337 )"],
        capture_output=True, text=True).stdout
    (h.out / "sockets.txt").write_text(out)
    ports = {}
    for line in out.splitlines():
        port = int(line.split()[2].rsplit(":", 1)[1])
        pids = {int(p) for p in re.findall(r"pid=(\d+)", line)}
        for name, c in clients.items():
            if pids & set(c.pids()):
                ports[name] = port
    return ports


def latest_links(h):
    lists = h.link_lists()
    return sorted(lists[-1][1]) if lists else None


def scenario(h, sig):
    clients = {name: h.open_client(name, window)
               for name, window in WINDOWS.items()}
    connected = h.wait_connections(3, 240)
    h.check("three-connected", connected,
            f"{len(h.connections())} connections logged by the server")
    if not connected:
        raise StepFailed("connections")

    ports = browser_ports(h, clients)
    by_port = {port: entity for entity, port in h.connections()}
    entities = {name: by_port.get(port) for name, port in ports.items()}
    h.check("clients-mapped",
            len(set(entities.values()) - {None}) == 3,
            f"ports {ports}, server entities {entities}")
    if len(set(entities.values()) - {None}) != 3:
        raise StepFailed("mapping")

    pace = Pace()
    games = {name: sync(h, c, Game(), "start")
             for name, c in clients.items()}
    play_all(h, clients, games, PLANS, 0, 3, pace)

    links = latest_links(h)
    h.check("three-linked", links == sorted(entities.values()),
            f"links before the signal: {links}")
    victim = clients["middle"]
    survivors = {name: c for name, c in clients.items() if c is not victim}
    signum = {"kill": signal.SIGKILL, "stop": signal.SIGSTOP}[sig]
    pids = victim.pids()
    h.log(f"sending {signum.name} to the middle browser: pids {pids}")
    victim.signal(signum)
    signalled = time.monotonic()

    expected = sorted(entities[name] for name in survivors)
    dropped = None
    while time.monotonic() - signalled < 30:
        if latest_links(h) == expected:
            dropped = time.monotonic() - signalled
            break
        time.sleep(0.2)
    h.check("middle-link-dropped", dropped is not None,
            f"links {latest_links(h)}, expected {expected}"
            + (f", {dropped:.1f} s after the signal" if dropped else ""))
    while time.monotonic() - signalled < 15 and not h.stale():
        time.sleep(0.2)
    stale = h.stale()
    h.check("middle-stale-disconnect", stale == [entities["middle"]],
            f"stale disconnects {stale}, middle is {entities['middle']}")

    for name, c in survivors.items():
        games[name] = sync(h, c, games[name], "after-signal")
    play_all(h, survivors, games, PLANS, 3, 6, pace)
    h.check("survivors-still-linked", latest_links(h) == expected,
            f"links at the end: {latest_links(h)}")
    h.check("one-stale-disconnect", h.stale() == [entities["middle"]],
            f"stale disconnects at the end: {h.stale()}")


if __name__ == "__main__":
    which = sys.argv[1] if len(sys.argv) > 1 else "kill"
    run(f"multi-client-{which}", (2880, 1080), 3,
        lambda h: scenario(h, which))
