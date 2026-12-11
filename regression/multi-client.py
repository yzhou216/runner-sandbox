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

Gravity runs in every game while the script serves the others.  A client is
served only while its active piece can still fall far enough for every key of
its plan entry to reach it; a piece that gravity locks in the meantime is
added to the model, and the plan entry goes to the next piece.

With three browsers rendering in software, a client draws 2 to 9 frames per
second.  It sends the keys pressed in one frame as one set, so two presses of
the same key in one frame would count once.  The script therefore sends a key
that moves, rotates or holds the piece only after the screen shows the effect
of the previous one.
"""

import copy
import math
import re
import signal
import subprocess
import sys
import time

from m2 import Game, StepFailed, compare, run

WINDOWS = {
    "left": (0, 0, 950, 1060),
    "middle": (960, 0, 950, 1060),
    "right": (1920, 0, 950, 1060),
}
# Short entries that keep the pieces off the spawn columns, where pieces
# locked by gravity alone pile up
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


# Gravity at level 0, which these plans never leave
ROW_SECONDS = 48 / 60
# Pieces gravity alone may lock between two looks at a client
GRAVITY_LOCKS = 6
# Rows a piece must still be able to fall when a state is checked
CHECK_ROOM = 3


def gravity_states(g):
    """The model, then the model after gravity alone locks 1, 2, ... pieces."""
    states = [g]
    while len(states) <= GRAVITY_LOCKS and states[-1].active is not None:
        states.append(copy.deepcopy(states[-1]))
        states[-1].settle()
    return states


def find(c, g):
    """Grab once and return (locks, state, room) for the first gravity state
    on screen, or None.  `room` is how far the active piece can still fall."""
    try:
        view = c.view(c.grab())
    except RuntimeError:
        return None
    for locks, state in enumerate(gravity_states(g)):
        dy, problems = compare(view, state)
        if not problems:
            room = state.drop_distance() - dy if state.active else 0
            return locks, state, room
    return None


# Seconds a key takes when the script waits for its effect, and when not
CHECKED_KEY_SECONDS = 0.8
KEY_SECONDS = 0.35


def changes_piece(g, key):
    """Whether the key visibly moves, rotates or holds the active piece."""
    if key not in ("Left", "Right", "Up", "space", "x") or g.active is None:
        return False
    after = copy.deepcopy(g)
    after.press(key)
    return (after.active.cells != g.active.cells
            or (after.held and after.held.kind) != (g.held and g.held.kind))


def room_needed(g, keys):
    """Rows the active piece must be able to fall while its state is checked
    and every key is sent: about 1.5 s plus the time of each key of gravity,
    the soft drops, and one row to spare."""
    model = copy.deepcopy(g)
    seconds, soft = 1.5, 0
    for key in keys:
        seconds += CHECKED_KEY_SECONDS if changes_piece(model, key) else KEY_SECONDS
        if key == "Down" and not model.hard_drop:
            soft += 1
        model.press(key)
    return math.ceil(seconds / ROW_SECONDS) + soft + 1


def send_keys(h, c, g, keys, step, timeout=5.0):
    """Send the keys of a plan entry one at a time.  After a key that moves,
    rotates or holds the piece, wait until the screen shows its effect; a
    key that was lost or applied twice fails the step here."""
    for index, key in enumerate(keys, 1):
        checked = changes_piece(g, key) and index < len(keys)
        c.press(key, g, gap=0 if checked else KEY_SECONDS)
        if not checked:
            continue
        deadline = time.monotonic() + timeout
        while True:
            _, _, problems = c.matches(g)
            if not problems:
                break
            if time.monotonic() > deadline:
                c.expect(f"{step}-key-{index}-{key}", g, 0, texts={})
            time.sleep(0.05)


def sync(h, c, g, step, timeout=60):
    """Find the model state on screen, allowing pieces that gravity locked
    while the client waited for its turn, and check it."""
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        found = find(c, g)
        if found and found[2] >= CHECK_ROOM:
            locks, state, _ = found
            h.log(f"{c.name}: {locks} piece(s) locked by gravity alone")
            c.expect(step, state, 1)
            return state
        time.sleep(0.1)
    c.expect(step, g, 0)
    return g


def play_all(h, clients, games, plans, first, last, stall=60):
    """Play entries first to last-1 of each client's plan, then check that
    the last piece locked.

    Every round looks at all clients and serves the one with the least room
    to spare among those whose active piece can still fall far enough for
    the keys of their next plan entry.  Pieces that gravity locks while a
    client waits are added to its model and do not use up plan entries.  The
    texts are checked at the end only, to keep the turns short.
    """
    ends = {name: min(last, len(plans[name])) for name in clients}
    entry = dict.fromkeys(clients, first)
    pending = list(clients)
    since = dict.fromkeys(clients, time.monotonic())

    def step(name):
        n = entry[name]
        return f"pieces-to-{n}-locked" if n == ends[name] else f"piece-{n + 1}"

    while pending:
        ready = []
        for name in pending:
            c, n = clients[name], entry[name]
            found = find(c, games[name])
            if found is not None:
                locks, g, room = found
                if locks:
                    h.log(f"{name}: {locks} piece(s) locked by gravity alone")
                    games[name] = g
                    since[name] = time.monotonic()
                need = (CHECK_ROOM if n == ends[name]
                        else room_needed(g, plans[name][n].split()))
                if room >= need:
                    ready.append((room - need, name, room))
                    continue
            if time.monotonic() - since[name] > stall:
                h.log(f"{name}: the screen matched no state of the model, "
                      f"allowing gravity locks, for {stall} s")
                c.expect(step(name), games[name], 0)
        if not ready:
            time.sleep(0.1)
            continue
        _, name, room = min(ready)
        c, g, n = clients[name], games[name], entry[name]
        if n == ends[name]:
            c.expect(step(name), g, 1)
            pending.remove(name)
        else:
            h.log(f"{name}: plan entry {n + 1} goes to {g.active.kind}, "
                  f"{room} rows of room")
            c.expect(step(name), g, 1, texts={})
            c.focus()
            send_keys(h, c, g, plans[name][n].split(), step(name))
            g.settle()
            entry[name] += 1
        since[name] = time.monotonic()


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

    games = {name: sync(h, c, Game(), "start")
             for name, c in clients.items()}
    play_all(h, clients, games, PLANS, 0, 3)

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
    play_all(h, survivors, games, PLANS, 3, 6)
    h.check("survivors-still-linked", latest_links(h) == expected,
            f"links at the end: {latest_links(h)}")
    h.check("one-stale-disconnect", h.stale() == [entities["middle"]],
            f"stale disconnects at the end: {h.stale()}")


if __name__ == "__main__":
    which = sys.argv[1] if len(sys.argv) > 1 else "kill"
    run(f"multi-client-{which}", (2880, 1080), 3,
        lambda h: scenario(h, which))
