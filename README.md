<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: fuzz the server with long random games, baseline and candidate

Each directory under `snapshots/` is a `git archive` of the block-dropping
game's milestone 2 and keeps the license of its project:

- `snapshots/baseline/` is the `milestone-2/` snapshot of
  `milestone-2/2026-12-10-server`, the `server` branch.
- `snapshots/candidate/` is `cleanup/server` (2ab15e2), with `client/src`
  from `cleanup/client` (f178630).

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

Run 48758850993.  The 22 seeds that differ between the snapshots are exactly
the seeds that fail on the baseline; the other 182 of 204 give identical
results.

| | baseline | candidate |
| --- | --- | --- |
| `hold-end-game.trace` | panics at tick 1 | passes, 2001 ticks |
| `tick-wrap.trace` | panics at tick 65535 | passes, 66062 ticks |
| Failing seeds of 200 | 18, Hold and `EndGame` | 0 |
| Ticks | 3826189 | 4000000 |
| Games | 3283 | 3508 |
| Top outs, `EndGame` | 707, 1378 | 752, 1512 |
| Leaves, kills, timeouts | 294, 279, 233 | 306, 303, 245 |
| Locks | 87894 | 92362 |
| Clears of 1, 2, 3, 4 rows | 13826, 1747, 551, 273 | 14274, 1821, 586, 287 |
| Level ups, top level | 730, 4 | 751, 4 |
| Hold swaps | 88174 | 94081 |
| Hold and `EndGame` messages without a panic | 20 | 41 |
| Failing long seeds of 4 | 4: 1 Hold and `EndGame`, 3 tick wrap | 0, top level 9 |
| Invariant failures, orphans included | 0 | 0 |

The rows from Ticks on count the 200 main seeds; a seed stops at its panic.

1. Hold and `EndGame` in one message panic the baseline server.
   `game_over_on_esc` runs before `swap_hold` in the server binary
   (`observer_order` prints `esc,drop,hold,move`), so the client's entities
   are despawned before the swap's `commands.entity(active).insert(...)`, and
   Bevy's default error handler panics: "Encountered an error in command
   `insert<common::data::Tetromino>` ... Entity despawned".  The panicking
   seeds are exactly those with `esc` before `hold`.  The client sends keys
   pressed in one frame in one message, so X and Escape together crash the
   server for every client.  The candidate's `swap_hold` returns early when
   the inputs also hold `EndGame` and uses `try_insert`; its replay of a first
   hold with `EndGame` ends the game and leaves no entity behind.
2. The baseline panics with "overflow when subtracting durations" in
   `disconnect_unresponsive_clients` at tick 65535 when lightyear's 16-bit
   tick wraps while a client is connected.  The candidate's `Time<Virtual>`
   clock passes 70000 ticks.

## Runs

- 48716786984: first run; the baseline panics on Hold and `EndGame`, and
  shard 0 ran out of threads, since every app leaked its own tokio runtime
  for websockets.
- 48718697459: one shared runtime, long seeds, and the candidate at
  b583f92.
- 48719783584: bots wait for their inputs (the latency is 0 ticks).
- 48721023643: bots stay idle while their piece rests, since an input in the
  tick of the lock moved the next piece; well bots.
- 48721797930: cancelled.
- 48721882562: steady bots only in slot 0; per seed comparison.
- 48758850993: the candidate at `cleanup/server` 2ab15e2 and
  `cleanup/client` f178630.

## Rerun or add a snapshot

```sh
rm -rf snapshots/candidate && mkdir -p snapshots/candidate
git -C <course checkout> archive cleanup/server | tar -x -C snapshots/candidate
rm -rf snapshots/candidate/client/src
git -C <course checkout> archive cleanup/client client/src | tar -x -C snapshots/candidate
git add -A snapshots && git commit -m "milestone-2: update the candidate snapshot"
git push && scripts/follow.sh
```

Any new directory under `snapshots/` gets its own job.  To replay a trace
against a built test binary:

```sh
FUZZ_REPLAY=fuzz/repro/hold-end-game.trace <test binary> tests::fuzz::fuzz \
  --exact --ignored --nocapture
```
