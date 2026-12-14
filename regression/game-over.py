#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Game over with one client, after game-over.sh of
milestone-2/2026-12-10-game-over.

With hard drop on, S, Z, L, J, T and O are placed so that the O clears the
bottom row (score 40), then every later piece is dropped where it spawns
until the next piece cannot spawn.  The server must drop the client's link,
log only empty link lists until the client reconnects, and start a fresh
game.  In that game two pieces are played, then Escape ends it the same way.
"""

import copy
import time

from m2 import Game, StepFailed, run, start_client

PLANS = [
    "Up Right Right Right Right Down",
    "Up Left Left Left Left Down",
    "Right Right Down Right",
    "Left Down Left",
    "Right Right Right Down",
    "Down",
]


def wait_link_gone(h, entity, timeout=15):
    """Wait until the latest link list no longer holds the entity."""
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        lists = h.link_lists()
        if lists and entity not in lists[-1][1]:
            return True
        time.sleep(0.2)
    return False


def check_links(h, name, old, new, timeout=10):
    """After the old link goes, the server logs only empty link lists until
    the new client connects, and the old link never comes back.

    The server logs the links once a second, so this waits for the first
    list that holds the new client."""
    deadline = time.monotonic() + timeout
    while True:
        lists = h.link_lists()
        with_old = [i for i, (_, links) in enumerate(lists) if old in links]
        last_old = with_old[-1] if with_old else -1
        with_new = [i for i, (_, links) in enumerate(lists)
                    if new in links and i > last_old]
        if (with_old and with_new) or time.monotonic() > deadline:
            break
        time.sleep(0.2)
    if not with_old:
        return h.check(f"{name}-links", False, f"{old} never in a link list")
    if not with_new:
        return h.check(f"{name}-links", False,
                       f"{new} not in a link list after {timeout} s")
    between = lists[last_old + 1:with_new[0]]
    later = lists[last_old + 1:]
    h.check(f"{name}-links-empty",
            all(links == [] for _, links in between)
            and not any(old in links for _, links in later),
            f"link lists from the last one with {old} ({lists[last_old][0]}) "
            f"to the first with {new} ({lists[with_new[0]][0]}): "
            + " ".join(f"[{', '.join(links)}]" for _, links in
                       lists[last_old:with_new[0] + 1]))
    h.check(f"{name}-links-new", lists[with_new[0]][1] == [new],
            f"first list with the new client: {lists[with_new[0]][1]}")


def end_and_reconnect(h, c, name, count):
    """Wait for the server to drop the client and for it to come back."""
    old = h.connections()[count - 1][0]
    gone = wait_link_gone(h, old)
    h.check(f"{name}-link-dropped", gone,
            f"{old} left the link list" if gone else f"{old} still linked")
    back = h.wait_connections(count + 1, 30)
    connections = h.connections()
    h.check(f"{name}-reconnected", back,
            f"connections: {[e for e, _ in connections]}")
    if not back:
        raise StepFailed(name)
    new = connections[count][0]
    g = Game()
    c.expect(f"{name}-fresh-game", g, 25)
    check_links(h, name, old, new)
    return g


def scenario(h):
    c = start_client(h)
    g = Game()
    c.expect("s-spawned", g, timeout=20)
    c.press("z", g)
    c.expect("hard-drop-on", g, 3)

    n = 0
    while True:
        n += 1
        keys = (PLANS[n - 1] if n <= len(PLANS) else "Down").split()
        after = copy.deepcopy(g)
        for key in keys:
            after.press(key)
        after.settle()
        ending = copy.deepcopy(after)
        ending.settle()
        if after.over:
            # This piece's lock leaves no room for the next one
            c.keys(keys, g)
            g.settle()
            break
        if ending.over:
            # The next piece falls a row at most and locks by itself, which
            # ends the game about 1.6 s after it spawns
            capture = c.stream()
            c.keys(keys, g)
            g.settle()
            c.expect(f"drop-{n:02d}-last-piece", g, 4, texts={},
                     stream=capture)
            g.settle()
            break
        c.keys(keys, g)
        g.settle()
        c.expect(f"drop-{n:02d}", g, 6)
    h.check("model-game-over", g.over and n == 14 and g.score == 40,
            f"the model ends after drop {n} with score {g.score}")
    h.log(f"game over expected after drop {n}")

    g = end_and_reconnect(h, c, "game-over", 1)
    c.keys(["Left", "Left", "Down", "Down"], g)
    c.expect("new-game-moved", g, 3)
    c.press("z", g)
    c.expect("new-game-hard-drop-on", g, 3)
    c.play("new-game-s-dropped", ["Down"], g, timeout=5)
    c.play("new-game-z-dropped", ["Down"], g, timeout=5)

    c.press("Escape")
    end_and_reconnect(h, c, "escape", 2)
    stale = h.stale()
    h.check("no-stale-disconnect", not stale,
            f"stale disconnects: {stale}" if stale else
            "the server dropped no client for missing heartbeats")


if __name__ == "__main__":
    run("game-over", (1024, 1080), 3, scenario)
