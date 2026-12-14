<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: server and client against the instructor's debug server and debug client

The block-dropping game of milestone 2 (Bevy 0.18.1, lightyear 0.26.4) played
against the instructor's prebuilt debug server (`debug-server.gz`, Linux) and
debug client (`debug-client.zip`, wasm) from
<https://www.cs.usfca.edu/~memre/272/milestone-2.html>.  The workflow fetches
both at run time and records their SHA-256:

```
6bb107bd72e7980daa376b35d46be174fa2fdb8a0fd00566582573e302a47016  debug-server.gz
19bd49f9dfae306a9b7e3c20525fcd2e35f7065f40027e0a74f664add70600c5  debug-client.zip
```

`regression/` is the suite of `milestone-2/2026-12-10-regression` (fa7cde0)
with one more check, `protocol-match`: no "protocol doesn't match" line and no
serialization error at WARN or ERROR in the server log or a browser console.
`.github/workflows/milestone-2-debug-interop.yml` builds and checks every
snapshot as that suite does, then plays six features (basic, lines-score,
hard-drop, hold, game-over, multi-client-stop) with five pairs, server+client,
where `reference` is the instructor's build.  All jobs run on `ubuntu-24.04`.

`snapshots/` holds `git archive` copies of the game, which keep the license of
their project:

- `fixed-baseline/`: server 87f4def and client 37701cb, each with `protocol:
  register Obstacle before Hold as the debug server does` (621089f, 46411d0).
- `fixed-candidate/`: `cleanup/server` at f5b92aa with `client/src/` from
  `cleanup/client` at 141dc3b, the same fix at their base.

## Registration order

lightyear numbers components, channels and messages in the order they are
registered.  On connection the server sends hashes of the message and channel
registries (type names in order, `lightyear-0.26.4/src/protocol.rs`), and the
client fails if they differ; the component registry is not hashed, and
channel modes are not part of the hash.  Every reliable mode uses the same
`ReliableSender`, so only the receiving side depends on the mode.

`<common::protocol::ProtocolPlugin as Plugin>::build` of the debug server
(symbols present, disassembled with `objdump`) and of the debug client (no
name section; found through the plugin's vtable and its `name` function)
register, in this order:

| | Debug server and debug client | Game before the fix |
|---|---|---|
| Components | SharedGameState, Tetromino, Block, Active, Next, Obstacle, Hold | SharedGameState, Tetromino, Block, Active, Next, Hold, Obstacle |
| Channels | InputChannel (SequencedReliable), Heartbeat (UnorderedReliable), client to server | the same |
| Messages | Inputs, Heartbeat, client to server | the same |
| `Input` variants | Left, Right, Down, Rotate, Hold, HardDrop, EndGame | the same |

## Results

Run 49212970000 (8d0a58c), the builds of regression run 49023378763 before the
fix: every pair of a game build with a debug build failed at its first lock,
hold or hard drop (`main-s-locked-z-spawned`, `main-first-hold`,
`main-s-hard-dropped`, `main-piece-01-S`, `main-drop-01`, `piece-2`).  Locked
blocks never showed, and the held piece did not either: Obstacle and Hold had
each other's network ID.  `protocol-match` passed, as the component order is
not checked.

Run 49214753870 (6cb8b1d), the fixed snapshots, attempt 4.  Three play jobs
of attempt 1 failed at `apt-get update` (403 from `packages.microsoft.com`)
and passed on a rerun of that job alone (attempts 2 to 4).

| | fixed-baseline | fixed-candidate | reference+reference | reference+fixed-baseline | reference+fixed-candidate | fixed-baseline+reference | fixed-candidate+reference |
|---|---|---|---|---|---|---|---|
| build | pass | pass | | | | | |
| fmt | pass | pass | | | | | |
| clippy-server | pass | pass | | | | | |
| clippy-client | pass | pass | | | | | |
| nextest | pass (11/11) | pass (21/21) | | | | | |
| basic | | | pass (50/50) | pass (50/50) | pass (50/50) | pass (50/50) | pass (50/50) |
| lines-score | | | pass (129/129) | pass (129/129) | pass (129/129) | pass (129/129) | pass (129/129) |
| hard-drop | | | pass (32/32) | pass (32/32) | pass (32/32) | pass (32/32) | pass (32/32) |
| hold | | | pass (37/37) | pass (37/37) | pass (37/37) | pass (37/37) | pass (37/37) |
| game-over | | | fail (54/56) | fail (54/56) | fail (54/56) | pass (81/81) | pass (81/81) |
| multi-client-stop | | | pass (65/65) | pass (63/63) | pass (64/64) | pass (64/64) | pass (67/67) |

`protocol-match` passed in all 30 play jobs.

### game-over with the debug server

`game-over-link-dropped` and `game-over-reconnected` fail with the debug
server whatever the client: after the game over the server keeps the link and
the client never reconnects, while the board freezes with the next piece
spawned on the stack.  From its disassembly:

- `common::board::disconnect_on_game_over` despawns `game_over.observer()`,
  the observer's own entity, as in the starter code, not the client.
- `spawn_next_tetromino` triggers `GameOver` on a collision and still spawns
  the piece.
- `deactivate_if_stuck` resets the lockdown timer only while the piece can
  fall, so a piece spawned on the stack never locks.

With the game's server, the link drops about 1 s after the game over and the
debug client reconnects.

### Notes on run 49212970000

- hold (reference+reference) never started: `curl` could not connect to
  `www.cs.usfca.edu` in four tries.
- basic (reference+reference) failed `main-gravity-level-0`: lightyear 0.26.4
  delivered one Rotate twice, and `basic.py` sends the L rotations with
  `press`, which does not undo a duplicate, so no frame matched the model's
  piece while measuring the fall.  Gravity read from the video is 0.79 to
  0.81 s per row, as in the game.
