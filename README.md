<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: three browser clients against one server, one of them taken away

`milestone-2/` is the `git archive` snapshot of the block-dropping game from
branch `milestone-2/2026-12-10-server`, under the license of its project.
The only change is a diagnostic module, `server/src/diag.rs`, registered in
`server/src/net.rs`: it logs the entities each client owns every 2 seconds,
the moment lightyear marks a client `Disconnected`, and how many owned
entities a client still has when its entity is despawned.  The game logic is
unchanged.

The `demo` job of `milestone-2-multi-client.yml` runs on `ubuntu-24.04`,
builds the server and the client (debug) as in the earlier session, and runs
`multi-client.sh` on a 2880x1080 Xvfb screen.  The script, adapted from that
session's `demo.sh`, opens three Firefox windows of 950x1060 side by side,
each with its own profile, and sends each window its own keys: the left one
moves pieces left with soft drops, the middle one turns hard drop on and
drops pieces at once, and the right one uses hold.  It then sends the middle
browser's process tree the signal of the matrix entry: `KILL`, which closes
its socket, or `STOP`, which freezes it with the socket left open.  The
other two keep playing.  `connections.txt` maps each window to its local
port, which the server logs as the client's remote id.

## Runs

- 48666538748: three clients connect and play independent games; after the
  middle browser is killed, its 19 owned entities are gone 1.5 seconds
  later, the heartbeat check drops its link 3.5 seconds later, and the
  other two keep playing.
- 48667929504 (artifacts `multi-client-KILL` and `multi-client-STOP`):
  - `KILL`: 157 ms after the kill, lightyear marks the client `Disconnected`
    and despawns its 19 entities through the `Lifetime::SessionBased`
    handling of `ControlledBy`; 3.06 seconds after its last heartbeat, the
    server logs `110v0 has been stale! disconnecting.` and drops the link.
    `despawn_owned_entities` then finds nothing left.
  - `STOP`: no `Disconnected`; 3.39 seconds after its last heartbeat, the
    server logs `110v0 has been stale! disconnecting.`, the client entity is
    despawned while owning 19 entities, and `despawn_owned_entities`
    despawns them.
