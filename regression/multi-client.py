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
"""

import copy
import re
import signal
import subprocess
import sys
import time

from m2 import Game, StepFailed, run

WINDOWS = {
    "left": (0, 0, 950, 1060),
    "middle": (960, 0, 950, 1060),
    "right": (1920, 0, 950, 1060),
}
PLANS = {
    "left": [
        "Left Left Left Down Down Down",
        "Right Right Right Right Down Down Down",
        "Up Left Left Left Left Down Down Down",
        "Up Right Right Right Down Down Down",
        "Up Up Down Down Down",
        "Left Down Down Down",
    ],
    "middle": [
        "z Up Right Right Right Down",
        "Left Left Left Left Down",
        "Up Up Down",
    ],
    "right": [
        "x Right Right Right Down Down",
        "Up Left Left Down Down",
        "x Left Left Left Down Down",
        "Right Right Right Right Down Down",
        "x Up Right Down Down",
        "Left Left Down Down",
    ],
}


def sync(h, c, g, step, timeout=60):
    """Find the model state on screen, allowing pieces that gravity locked
    while the client waited for its turn."""
    candidates = [g]
    for _ in range(3):
        candidates.append(copy.deepcopy(candidates[-1]))
        candidates[-1].settle()
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        for locked, candidate in enumerate(candidates):
            _, _, problems = c.matches(candidate)
            if not problems:
                h.log(f"{c.name}: {locked} piece(s) locked by gravity alone")
                c.expect(step, candidate, 1)
                return candidate
        time.sleep(0.1)
    c.expect(step, g, 0)
    return g


def play_all(h, clients, games, plans, first, last, stall=45):
    """Play pieces first to last-1 of each client's plan, serving each
    client as soon as its next piece has spawned, then check that the last
    piece locked."""
    todo = {name: list(range(first, min(last, len(plans[name])))) + ["locked"]
            for name in clients}
    since = {name: time.monotonic() for name in clients}
    while any(todo.values()):
        acted = False
        for name, c in clients.items():
            if not todo[name]:
                continue
            g = games[name]
            n = todo[name][0]
            step = (f"piece-{n + 1}-{g.active.kind}" if n != "locked"
                    else f"pieces-to-{min(last, len(plans[name]))}-locked")
            _, _, problems = c.matches(g)
            if problems:
                if time.monotonic() - since[name] > stall:
                    c.expect(step, g, 0)
                continue
            todo[name].pop(0)
            c.expect(step, g, 1)
            if n != "locked":
                c.focus()
                c.keys(plans[name][n].split(), g)
                g.settle()
            since[name] = time.monotonic()
            acted = True
        if not acted:
            time.sleep(0.1)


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
