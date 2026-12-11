<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: soak test of the game server with headless WebSocket clients

The `milestone-2 soak` workflow runs the real `server` binary of the
block-dropping game against headless clients over WebSocket on
`ubuntu-24.04` runners (4 vCPUs; the server is pinned to CPUs 0 and 1, the
clients to CPUs 2 and 3).  Each snapshot gets the same load generator and
server diagnostics from `soak/apply.sh`; neither is part of the course
repository.

- `snapshots/baseline/`: the `server` branch, with the WebAssembly client of
  the `client` branch when it was stacked on `server`.
- `snapshots/candidate/`: `cleanup/server` at 305f125, with
  `client/src/board.rs` from the `client` branch (37701cb).

## Files

- `soak/loadgen/`: a binary crate with many virtual clients in one process.
  Each is its own Bevy app with lightyear's client plugins and the game's
  protocol, spawned like the browser client (`RawClient`,
  `WebSocketClientIo`), and all share one tokio runtime and one thread that
  updates them at 64 Hz.  A client sends a heartbeat every second and either
  random inputs (`--input-hz`) or, with `--play stack`, the moves that place
  each piece where Dellacherie's heuristic chooses, one input per frame,
  keeping cell (9, 0) empty so that every cleared line has blocks below it.
  `--passive`, `--exit clean|silent|stay`, and the life and respawn options
  make clients idle, leave, go silent, or reconnect.  It writes per-second
  totals, events, and per-client summaries as CSV.
- `soak/diag/soak.rs`: a server module that prints one `SOAK` line per second
  (lightyear tick, fixed steps, updates, longest update, clients, sessions,
  `PeerMetadata` entries, entities, entities owned per client, orphans) and a
  `SOAK_PANIC` line on a panic.  `SOAK_FRAME_WAIT_US` sets a wait per update,
  `SOAK_EXIT_AFTER_S` exits cleanly, and `SOAK_BLOCKS` counts lines cleared
  and writes to existing blocks, split into moves and rewrites of the same
  cell.
- `soak/apply.sh`, `soak/run.sh`, `soak/sample.py` (CPU, RSS, threads, and
  per-connection TCP bytes from `/proc` and `ss` every second), and
  `soak/analyze.py` (`summary.md`, `summary.json`, and plots).

Suites, one job each: `soak` (1, 10, 50, and 100 clients for 60 s on debug
and release, bandwidth with passive clients, two update-rate caps, clients
that never send a heartbeat, and 10 minutes of churn with about 20 clients
that leave cleanly, are killed, or go silent), `longrun` (five stacking
clients on a debug and a release server for 2150 s), `growth` (one and five
stacking clients for 120 s, and 60 s under heaptrack), and `lines` (ten
stacking clients for 180 s).

## Rerun with another snapshot

1. `git -C <repository> archive <commit> | tar -x -C snapshots/<name>`
2. Add `<name>` to `matrix.snapshot` in
   `.github/workflows/milestone-2-soak.yml`, and remove the `exclude` entries
   to run every suite on every snapshot.
3. Push.  Each job uploads `soak-<snapshot>-<suite>` with
   `out/<snapshot>-<suite>/summary.md`, the CSV files, the server logs, and
   the plots; the summary is also on the job's page.

## Results

### Memory growth of 32 bytes per update per connected client

| snapshot | profile | clients | updates/s | RSS growth | per update per client |
|---|---|---|---|---|---|
| baseline | debug | 1 | 110029 | 3.36 MiB/s | 32.0 B |
| baseline | debug | 5 | 66725 | 10.18 MiB/s | 32.0 B |
| baseline | release | 1 | 133322 | 4.07 MiB/s | 32.0 B |
| baseline | release | 5 | 86109 | 13.14 MiB/s | 32.0 B |
| candidate | debug | 5 | 937 | 518 MiB/h over 2084 s | 32.2 B |
| candidate | release | 5 | 937 | 518 MiB/h over 2084 s | 32.2 B |

The memory is freed when the client leaves.  heaptrack with one client for
60 s on the baseline debug server: 268.44 MB of the 269.70 MB peak heap from

    lightyear_utils-0.26.4/src/ready_buffer.rs:40
    lightyear_transport-0.26.4/src/packet/stats_manager.rs:82
    lightyear_transport-0.26.4/src/packet/header.rs:143
    lightyear_transport-0.26.4/src/plugin.rs:95  TransportPlugin::buffer_receive

and 80.73 KB still allocated at exit.  `buffer_receive` passes
`time.delta()` to `PacketHeaderManager::update`, and
`PacketStatsManager::update` drains entries older than `real - 5 s`, which
saturates to zero, then pushes one 32-byte `(Duration, PacketStats)` entry
per update for every link.  Upstream fixed it in lightyear 0.27.0 with
f4622706d (#1513), which passes `time.elapsed()`.  The candidate's 1 ms wait
keeps the same 2.10 MB site on top under heaptrack.

### Scale, candidate (run 48764424352)

| profile | clients | CPU % | RSS max MiB | ticks/s mean (min) | updates/s | server to client B/s per client | packets/s per client |
|---|---|---|---|---|---|---|---|
| debug | 0 | 1.8 | 16.7 | 64.0 (63.9) | 942 | | |
| debug | 1 | 3.2 | 19.3 | 64.0 (63.9) | 941 | 4199 | 76.7 |
| debug | 10 | 10.4 | 36.6 | 64.0 (63.9) | 941 | 4352 | 76.9 |
| debug | 50 | 66.3 | 77.0 | 64.0 (62.8) | 585 | 4498 | 77.4 |
| debug | 100 | 109.5 | 73.2 | 63.9 (62.9) | 88 | 2501 | 33.3 |
| release | 0 | 1.7 | 13.0 | 64.0 (63.9) | 942 | | |
| release | 1 | 3.1 | 15.4 | 64.0 (63.9) | 941 | 4197 | 77.0 |
| release | 10 | 9.6 | 31.1 | 64.0 (63.9) | 941 | 4305 | 76.8 |
| release | 50 | 48.8 | 88.4 | 64.0 (63.0) | 851 | 4435 | 78.3 |
| release | 100 | 106.2 | 85.8 | 64.0 (63.3) | 192 | 3471 | 52.7 |

The baseline uses 100% of a core with no client (203210 updates/s debug,
211796 release) and its RSS grows as above: 1108 MiB at 50 clients after
60 s (debug), 1616 MiB (release).  Its ticks/s stays at 64 (minimum 62.7 at
100 clients, debug).

### Other findings

- Tick wrap: the baseline debug and release servers panic at 1024.0 s
  uptime (05:16:14.32Z, started 04:59:10.29Z, run 48717126029) with
  `overflow when subtracting durations` in
  `server::net::disconnect_unresponsive_clients`, last tick 65475, exit
  status 101; also in run 48678973079.  The candidate ran 2153 s past the
  wraps at 1024 s and 2048 s on both profiles (runs 48717126029 and
  48764424352).
- Clients that never send a heartbeat: the baseline kept 12 of 12 for 12 s;
  the candidate dropped 35 of 35 after 3.93 s on average (maximum 3.98 s).
  Clients that go silent after heartbeating are dropped after 3.5 s on
  average (maximum 4.0 s) in both.
- `PeerMetadata` entries: the stale timeout and the game over despawn the
  client entity directly, and lightyear removes the entry only when
  `Disconnected` is added.  After 10 minutes of churn and a drain with no
  clients, 241 (baseline) and 238 (candidate) entries remain.
- Churn: entities return to 102 after the drain, with no orphans; RSS stays
  between 550 and 1040 MiB on the baseline and rises from 17 to 78 MiB on the
  candidate, 57 MiB after the drain.
- `SharedGameState` is replicated 37 to 39 times per second per client,
  passive clients included (3.6 to 3.8 KB/s), since its `gravity_timer`
  changes every fixed step.
- Line clears (`lines`): the baseline rewrote 6438 blocks in place over 682
  lines (9.44 per line) and the candidate 0 over 675; both moved 7.4 to 7.6
  blocks per line.  The client ignores a rewrite of an equal value.

## Runs

- 48678973079 (b12b60b): baseline soak and longrun.
- 48717126029 (fdb964b): baseline and candidate b583f92, soak and longrun.
- 48764424352 (ec68246): baseline growth and lines; candidate 305f125 soak,
  longrun, growth, and lines.  The baseline's stacking clients of the
  cancelled run 48760782487 sent several inputs per frame, of which the
  sequenced input channel kept only the newest.
