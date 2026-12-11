<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: server benchmark per tick and per client, baseline against a candidate

`milestone-2/baseline/` is a `git archive` of the block-dropping game's
milestone 2; its `server/`, `common/` and `Cargo.lock` match the `server`
branch at 87f4def.  It keeps the license of its project.  `milestone-2/bench/`
holds the benchmark, which is never committed to the course repository.  All
jobs run on `ubuntu-24.04`.

## Benchmark

`bench/apply.sh <snapshot>` copies `bench.rs` to `server/src/tests/` and
declares it in `tests.rs`, and adds `profile.rs` when `game_logic.rs` still
defines the four fixed-step systems.  The tests are `#[ignore]` and run with
`cargo test --lib --features test [--release] -- tests::bench:: --ignored`.
They use only `build_app`, `net::ServerPlugin`, `controlled_by`,
`replicate_to`, `ProtocolPlugin`, `GameConfig` and the components in `common`.

- Micro: `MinimalPlugins`, `ServerPlugins` and `build_app` without IO, with N
  fake clients (`ClientOf` and `RemoteId`) that each own a game as
  `handle_connected` starts it, for N in 1, 8, 32 and 128.  Boards start with
  about 105 obstacles in 13 partly filled rows; between ticks, untimed, the
  lowest rows of a stack above row 13 are completed, so lines clear and games
  never end.  Every fourth tick, each client triggers one `ReceivedInput`
  (Left 5, Right 5, Rotate 4, Down 4, Hold 1, HardDrop 1).  A tick is the
  input events plus one `App::update` with one fixed step.
- End to end: `ServerPlugin` as the server binary runs it, with N lightyear
  clients over crossbeam channels (1, 8, 32 and 64 in release; 1, 8 and 32 in
  dev).  Timed: the server update, its fixed step (`FixedFirst` to
  `FixedLast`), and `ReplicationSystems::Send`.  Each client counts received
  bytes, packets and changed `SharedGameState`, `Tetromino` and `Block`.  The
  replication interval is 15 ms (`BENCH_REPLICATION_MS`): the benchmark
  advances time by a whole 15.625 ms tick per update, so the configured 16 ms
  would send every second tick, while the server binary loops without waiting
  and sends about every 16 ms.
- Profile: release only, time of each fixed-step system with marker systems
  between them.

Each job runs 5 repetitions (3 in dev) of 200 warm-up and 2000 measured
ticks.  `compare.py` reports the median of the repetitions' means and their
range.

## Workflow

`milestone-2-server-bench.yml` runs a release and a dev job for each directory
`milestone-2/*/` with a `server/Cargo.toml`.  A job for a snapshot other than
the baseline also builds and runs the baseline on the same runner, because the
runners of one run have different CPUs.  The `compare` job prints the tables
to the run summary and uploads them with the JSON results as the `comparison`
artifact.  The dev job restores and saves `~/.cargo/registry`, `~/.cargo/git`
and `milestone-2/target` under `milestone-2-ubuntu-24.04-`; the release job
uses `milestone-2/target/release` under `milestone-2-release-ubuntu-24.04-`.
The caches are saved after the build and only when no cache was restored.

## Runs

- 48678249428: baseline only, cold caches, 16 ms replication interval
  (replication on every second tick).
- 48681534347: baseline only, 15 ms interval, replication timed, N up to 64.
  Release on Intel Xeon 6975P-C, dev on AMD EPYC 9V74.
- 48716314559: the `server` branch added as `candidate`, identical to the
  baseline in `server/` and `common/`.  On the same runner the candidate was
  within 1.6% of the baseline in the micro benchmark and within 5.5% end to
  end.  Against the baseline job on another CPU (AMD EPYC 9V74 against 9V45),
  the same code was 30% to 37% faster.  The candidate was removed afterwards.

## Baseline, run 48681534347

Microseconds per tick; a tick at 64 Hz lasts 15,625 µs.

| N | micro tick | micro fixed step | e2e server update | e2e replication | e2e p95 | micro tick, dev |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 13.9 | 8.4 | 25.8 | 9.7 | 33.9 | 18.9 |
| 8 | 72.0 | 62.4 | 317.2 | 224.9 | 365.5 | 99.9 |
| 32 | 288.7 | 251.9 | 3,326.6 | 2,957.5 | 3,433.6 | 420.8 |
| 64 | | | 12,718.6 | 11,947.4 | 13,051.8 | |
| 128 | 1,391.4 | 1,054.7 | | | | 2,263.7 |

The dev end-to-end server update was 45.2, 695.8 and 8,653.5 µs for N of 1, 8
and 32.  Each client received 6.0 to 6.8 KiB and 65 packets per second, with
64 `SharedGameState` updates per second, one per replication message, about
11 `Tetromino` and 18 `Block` updates.  At N = 128 the fixed step splits into
`gravity` 219, `deactivate_if_stuck` 232, `delete_full_lines` 389 and
`spawn_next_tetromino` 217 µs.  Run 48716314559 measured 17,591 µs for N = 64
on AMD EPYC 9V74.  The client logs `Received despawn for an entity that does
not exist` when blocks are spawned and despawned between two replication
messages.

## Adding a candidate

```sh
cd "$(mktemp -d)"
gh repo clone yzhou216/runner-sandbox -- --branch milestone-2/2026-12-10-server-bench --single-branch
cd runner-sandbox
git rm -rq --ignore-unmatch milestone-2/candidate
mkdir milestone-2/candidate
git -C <course repository> archive cleanup/server | tar -x -C milestone-2/candidate
git add -A milestone-2/candidate
git commit -m "milestone-2: add the cleaned-up server as the candidate"
git push
RUNNER_SANDBOX_REPO=yzhou216/runner-sandbox scripts/follow.sh
gh run download <run> -R yzhou216/runner-sandbox -n comparison
```

Read the table of changes on the same runner.
