<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: fuzz the server with long random games, baseline and candidate

Each directory under `snapshots/` is a `git archive` of the block-dropping
game's milestone 2 and keeps the license of its project:

- `snapshots/baseline/` is the `milestone-2/` snapshot of
  `milestone-2/2026-12-10-server`, the `server` branch.
- `snapshots/candidate/` is `cleanup/server` (b583f92), with
  `client/src/board.rs` from `client` (37701cb).

`fuzz/` holds the harness, which is not part of either snapshot.  All jobs
run on `ubuntu-24.04`.

## Harness

`fuzz/apply.sh <snapshot>` copies `fuzz/fuzz.rs` to
`server/src/tests/fuzz.rs` and appends `mod fuzz;` to `server/src/tests.rs`
unless it is there.  The module adds two ignored tests: `fuzz` and
`observer_order`.

- Clients connect through the crossbeam transport, as in
  `tests/net.rs`, so inputs go through `handle_input`, heartbeats through
  `handle_heartbeat`, and ownership through lightyear's `ControlledBy`.  Each
  link has its own `PeerAddr`, so each client has its own peer ID.  Fake
  clients at the ECS level would need fake lightyear state, since
  `replicate_to` needs a `RemoteId`.
- A seed sets the piece bag (`FixedSeed`), 1 to 3 client slots, and the
  input policies.  A slot reconnects after its game ends.  Policies: random
  key subsets at gaps of 1 to 64 ticks with occasional `EndGame`, and bots
  that place pieces with a board heuristic, some of which build a well for
  three and four row clears.  Clients are also killed (link despawned), leave
  (`Disconnecting`), or freeze until the server times them out.
- Each seed spawns `seed % 8` empty entities before the game's observers,
  which gives 5 different orders of the `ReceivedInput` observers.
- After every server tick, per client: at most one state, private state,
  lockdown timer, active, next and held piece; cells inside x 0..10 and
  y 0..23; no overlap of the active piece and the obstacles; no shared
  obstacle cells; no full row; next and held pieces in their windows; no
  entities of a gone owner or without an owner after 2 ticks; `EndGame` and
  a graceful disconnect remove the client within 3 ticks, and a frozen client
  times out within 400 ticks.  The fixed update must match
  a model of gravity, lockdown, locking, line clearing, scoring and spawning.
  The input handling must match a model of moves, hold swaps and the hard
  drop toggle in the order in which the observers run; ticks without input
  must leave the client unchanged, which checks isolation between clients.
  The score only grows by 40, 100, 300 or 1200 times (level + 1), consistent
  with the lines cleared, and the level grows by at most 1.  A panic fails
  the seed.
- A failure prints the seed, the tick, the board before, between and after
  the tick, and a trace shrunk by removing steps and closing gaps.
  `FUZZ_REPLAY=<trace>` replays a trace.  `fuzz/repro/` holds the
  reproducers below.
- `fuzz/run.sh <test binary> <out>` replays `fuzz/repro/`, runs 200 seeds of
  20000 ticks in 4 processes, then 4 seeds of 70000 ticks, past the wrap of
  lightyear's 16-bit tick at tick 65536.

The workflow `milestone-2 fuzz` runs one job per snapshot directory and a
`verdict` job that fails unless every seed passes, and that compares each
snapshot with the baseline seed by seed.  The harness is deterministic, so
the comparison is exact.

## Results

Run 48721882562.  The baseline and the candidate give identical results for
201 of 204 seeds.  Main phase, per snapshot: 200 seeds, 3826189 ticks, 3283
games, 707 top outs, 1378 `EndGame`, 294 leaves, 279 kills, 233 timeouts,
87894 locks, clears of 1 to 4 rows 13826, 1747, 551 and 273, 730 level ups up
to level 4, and 88174 hold swaps.  The long seeds reach level 9.  No invariant
failed.  Two problems showed up:

1. Hold and `EndGame` in one message panic the server in both snapshots,
   in 18 of 200 seeds and 1 long seed.  `game_over_on_esc` runs before
   `swap_hold` in the server binary (`observer_order` prints
   `esc,drop,hold,move`), so the client's entities are despawned before the
   swap's `commands.entity(active).insert(...)`, and Bevy's default error
   handler panics: "Encountered an error in command
   `insert<common::data::Tetromino>` ... Entity despawned".  The panicking
   seeds are exactly those with `esc` before `hold`; 20 such messages under
   the other orders passed with no orphans.  The client sends keys pressed in
   one frame in one message, so X and Escape together crash the server for
   every client.  Reproducer: `fuzz/repro/hold-end-game.trace`.
2. The baseline panics with "overflow when subtracting durations" in
   `disconnect_unresponsive_clients` at tick 65535 in 3 of 4 long seeds,
   when the 16-bit tick wraps while a client is connected.  The candidate's
   `Time<Virtual>` clock passes 70000 ticks.  Reproducer:
   `fuzz/repro/tick-wrap.trace`.

## Runs

- 48716786984: first run; the baseline panics as above, and shard 0 ran out
  of threads, since every app leaked its own tokio runtime for websockets.
- 48718697459: one shared runtime, long seeds, and the candidate.
- 48719783584: bots wait for their inputs (the latency is 0 ticks).
- 48721023643: bots stay idle while their piece rests, since an input in the
  tick of the lock moved the next piece; well bots.
- 48721797930: cancelled.
- 48721882562: steady bots only in slot 0; per seed comparison.

## Rerun or add a snapshot

```sh
mkdir -p snapshots/candidate
git -C <course checkout> archive cleanup/server | tar -x -C snapshots/candidate
git -C <course checkout> show refs/heads/client:client/src/board.rs \
  > snapshots/candidate/client/src/board.rs
git add snapshots && git commit -m "milestone-2: update the candidate snapshot"
git push && scripts/follow.sh
```

To replace a snapshot, remove its directory first.  Any new directory under
`snapshots/` gets its own job.
