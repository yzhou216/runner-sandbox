<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: server benchmark per tick and per client, baseline against a candidate

`milestone-2/baseline/` is a `git archive` of the block-dropping game's
milestone 2; its `server/`, `common/` and `Cargo.lock` match the `server`
branch at 87f4def.  `milestone-2/candidate/` is `cleanup/server` at b583f92.
Both keep the license of their project.  `milestone-2/bench/` holds the
benchmark, which is never committed to the course repository.  All jobs run on
`ubuntu-24.04`.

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
  rows just below the top of a stack above row 13 are completed, as a locking
  piece would, so lines clear, the rows below stay, and games never end.
  Every fourth tick, each client triggers one `ReceivedInput` (Left 5,
  Right 5, Rotate 4, Down 4, Hold 1, HardDrop 1).  A tick is the input events
  plus one `App::update` with one fixed step.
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

Both tests fail unless `CARGO_MANIFEST_DIR` is the server of the snapshot that
`BENCH_SNAPSHOT` names.

Each job runs 5 repetitions (3 in dev) of 200 warm-up and 2000 measured
ticks.  `compare.py` reports the median of the repetitions' means and their
range.

## Workflow

`milestone-2-server-bench.yml` runs a release and a dev job for each directory
`milestone-2/*/` with a `server/Cargo.toml`.  A job for a snapshot other than
the baseline also runs the benchmark and the profile of the baseline on the
same runner, because the runners of one run have different CPUs.  The
snapshots build their crates to the same paths in the shared target directory,
so the job runs one snapshot after the other and touches each snapshot's files
first, which makes cargo rebuild them.  The `compare` job prints the tables to
the run summary and uploads them with the JSON results as the `comparison`
artifact.  The dev job restores and saves `~/.cargo/registry`, `~/.cargo/git`
and `milestone-2/target` under `milestone-2-ubuntu-24.04-`; the release job
uses `milestone-2/target/release` under `milestone-2-release-ubuntu-24.04-`.
The caches are saved after the build and only when no cache was restored.

## Runs

- 48678249428: baseline only, cold caches, 16 ms replication interval
  (replication on every second tick).
- 48681534347: baseline only, 15 ms interval, replication timed, N up to 64.
- 48716314559: the `server` branch as `candidate`, identical to the baseline
  in `server/` and `common/`.  Both runs of a job executed the same binary
  (see the next run), so this measures repeat noise on one runner: within 1.6%
  in the micro benchmark and 5.5% end to end.  Against the baseline job on
  another CPU, the same code was 30% to 37% faster.
- 48720752891: `cleanup/server` at b583f92 as `candidate`.  Invalid: both
  snapshots build their crates to the same path in the shared target
  directory, and the baseline build overwrote the candidate's binary before
  either ran.  The job now touches a snapshot's files before its runs, so cargo
  rebuilds it, and the tests assert that `CARGO_MANIFEST_DIR` is the
  snapshot's.  Line clears also moved from the bottom rows to the rows below
  the stack top, where blocks below a cleared line exist.
- 48759639506: `cleanup/server` at b583f92 against the baseline, results
  below.  Every run compiled and executed its own snapshot.

## Baseline against cleanup/server, run 48759639506

Same runner: release on AMD EPYC 9V74, dev on Intel Xeon 6975P-C.
Microseconds per tick, baseline -> candidate; a tick at 64 Hz lasts
15,625 µs.

| N | micro tick | micro fixed step | e2e server update | e2e fixed step | e2e replication |
| --- | --- | --- | --- | --- | --- |
| 1 | 18.3 -> 10.7 (-42%) | 12.6 -> 5.0 | 33.8 -> 27.2 (-19%) | 12.8 -> 5.9 | 14.4 -> 14.1 |
| 8 | 97.1 -> 43.9 (-55%) | 86.4 -> 33.6 | 445.1 -> 384.0 (-14%) | 94.5 -> 39.4 | 328.1 -> 324.5 |
| 32 | 393.5 -> 205.2 (-48%) | 350.7 -> 163.4 | 4,812.5 -> 4,734.9 (-2%) | 380.0 -> 189.9 | 4,341.5 -> 4,460.6 |
| 64 | | | 18,044.5 -> 18,352.6 (+2%) | 785.5 -> 441.2 | 17,013.3 -> 17,660.6 |
| 128 | 1,841.0 -> 1,274.8 (-31%) | 1,451.0 -> 888.0 | | | |

Dev micro tick: 17.6 -> 12.3, 91.4 -> 52.5, 381.8 -> 254.1 and 2,142.3 ->
1,840.6 µs; dev e2e server update: 38.2 -> 31.2, 606.0 -> 561.8 and 7,012.6
-> 6,838.5 µs for N of 1, 8 and 32.

Per-system profile, release, µs per tick:

| N | gravity | deactivate_if_stuck | delete_full_lines | spawn_next_tetromino |
| --- | --- | --- | --- | --- |
| 1 | 2.4 -> 1.9 | 2.5 -> 2.1 | 4.3 -> 0.3 | 2.3 -> 0.3 |
| 8 | 18.1 -> 13.3 | 18.4 -> 15.2 | 32.4 -> 3.1 | 17.3 -> 1.7 |
| 32 | 72.6 -> 54.2 | 73.9 -> 62.3 | 135.6 -> 30.9 | 68.8 -> 14.1 |
| 128 | 297.7 -> 220.4 | 302.1 -> 258.3 | 588.7 -> 262.9 | 280.1 -> 139.2 |

Per client and second, release: 8.2 to 9.3 KiB -> 5.1 to 5.3 KiB, 66.3 to
67.2 -> 64.0 packets, 63.5 to 63.8 -> 64.0 `SharedGameState` updates, 12.0 to
12.1 `Tetromino` and 2.7 to 2.8 `Block` changes in both, with 0.54 to 0.60
lines.  Lightyear applies a received component only when its value changes,
so the baseline's rewrites of blocks that do not move show up in bytes and
packets only.  Replication time stays within 4% of the baseline: it scales with
N squared, and N = 64 exceeds the tick in both on this CPU.  The client logs `Received despawn for
an entity that does not exist` when blocks are spawned and despawned between
two replication messages.

## Adding a candidate

```sh
cd "$(mktemp -d)"
gh repo clone yzhou216/runner-sandbox -- --branch milestone-2/2026-12-10-server-bench --single-branch
cd runner-sandbox
git rm -rq --ignore-unmatch milestone-2/candidate
mkdir milestone-2/candidate
git -C <course repository> archive <commit> | tar -x -C milestone-2/candidate
git add -A milestone-2/candidate
git commit -m "milestone-2: add <commit> as the candidate"
git push
RUNNER_SANDBOX_REPO=yzhou216/runner-sandbox scripts/follow.sh
gh run download <run> -R yzhou216/runner-sandbox -n comparison
```

Read the tables of changes on the same runner.
