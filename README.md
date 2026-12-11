<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: client and server build profiles measured in Firefox and Chrome

`milestone-2/` is the snapshot from `milestone-2/2026-12-10-server` (server
and WebAssembly client implemented), unchanged and under the license of its
project.  The workflow applies three patches from `patches/` before building:

- `wasm-release-profiles.patch`: `[profile.wasm-release]` (inherits release,
  `lto = "fat"`, `codegen-units = 1`, `opt-level = "z"`), `wasm-release-s`
  (the same with `opt-level = "s"`) and `wasm-release-thin` (`lto = "thin"`,
  `codegen-units = 16`).
- `client-bench.patch`: Bevy's `FrameTimeDiagnosticsPlugin` and
  `LogDiagnosticsPlugin`, and probes that post `performance.now()` marks and
  per-frame times to the web server (`dt`: time between frames; `work`: start
  of `First` to the end of the render sub-app; `main`: `First` to `Last`).
- `server-bench.patch`: update and fixed-tick durations every 5 s, and
  `BENCH_WAIT_MS`, which makes the schedule runner wait that long per update.

`bench/build.sh` builds each profile from scratch in its own target
directory, then after a one-line edit to `client/src/main.rs` and after
undoing it, runs `wasm-bindgen` 0.2.115 and `wasm-opt` (binaryen
`version_133`) and records sizes (`bench/sizes.py`).  `bench/bench.py`
serves every build (`bench/serve.py`), starts the game server with the
`Deterministic` bag, and under Xvfb opens a fresh browser profile per run:

- load runs: 3 per build and repetition; marks plus the first screen grab
  (10 per second) that shows the board and the first piece;
- 60 s sessions: the same keys every 0.5 s (Left, Left, Up, Right, Right,
  Up; `x` at 20 s and 40 s), processor time of the browser's process tree and
  the server from `/proc`;
- builds in the order of the list, then reversed for the second repetition.

`bench/report.py` and `bench/chart.py` make the tables and the chart.  Both
browsers render WebGL 2 in software (llvmpipe), which Bevy warns about, so
the frame rate is bound by the browser, not the client.

## Runs

All on `ubuntu-24.04` with 4 vCPUs, Firefox 161.0 and Chrome 158.0.8127.88.

- 48678530172: cancelled by the next push.
- 48678550575: `build` (3 jobs; dev and release on AMD EPYC 9V74,
  wasm-release on 9V45, wasm-release-s and -thin on 9V74) and `measure`
  (runner A, EPYC 9V74): Firefox, servers, Chrome.
- 48717183069: `build-timing` (every profile on one EPYC 9V45),
  `remeasure (firefox)` (runner B, Intel Xeon 6975P-C) and
  `remeasure (memory)`, both on the builds of 48678550575.

## Client

Sizes are identical in both runs.  Build times are from `build-timing`, with
`wasm-bindgen` and `wasm-opt` included; "edit" uses the mean of the two edit
rebuilds, and the `-O3` rows take their `wasm-opt` time from 48678550575.  Load is the median first rendered board in Firefox, in ms after
navigation (6 loads); work is the mean per frame over two sessions.

| build | raw MB | brotli MB | scratch s | edit s | load A | load B | work A ms | work B ms |
|---|---|---|---|---|---|---|---|---|
| dev | 110.5 | 8.60 | 549 | 23 | 2967 | 2543 | 6.52 | 4.44 |
| release | 96.4 | 7.41 | 300 | 13 | 2804 | 2266 | 5.37 | 3.74 |
| release + wasm-opt -Oz | 35.1 | 6.10 | 371 | 84 | - | 1837 | - | 3.58 |
| wasm-release (z) | 47.7 | 4.78 | 258 | 125 | 2127 | - | 5.92 | - |
| wasm-release + -Oz | 17.7 | 3.78 | 277 | 145 | 1933 | 1640 | 5.69 | 4.08 |
| wasm-release + -O3 | 19.7 | 3.77 | 284 | 151 | - | 1658 | - | 3.90 |
| wasm-release-s + -O3 | 24.6 | 4.22 | 359 | 211 | 1972 | 1656 | 5.04 | 3.05 |
| wasm-release-thin + -Oz | 24.9 | 4.79 | 290 | 144 | 2026 | - | 6.27 | - |

- The name section is 44 to 66 % of every module that skips `wasm-opt`.
- Frame rate was the same for every build: 27.8 to 28.9 fps on runner A,
  35.5 to 36.9 on runner B.  Firefox's processes used 257 to 259 % of a core
  for every build; the parent process (software compositing) took about
  241 %, the content process 12 to 18 %, lowest for wasm-release-s.
- Chrome (runner A, 2 loads and one session each): dev first board 2969 ms,
  wasm-release + -Oz 1505 ms, wasm-release-s + -O3 1527 ms; 24.0, 26.2 and
  24.9 fps; work 6.44, 5.52 and 4.81 ms; largest process 404, 283 and
  283 MB.  The game connects, takes keys and plays in Chrome.

## Server

Run 48678550575, 60 s with 1 or 3 Firefox clients playing.  `busy` is the
server as written (`MinimalPlugins` loops without waiting); `wait1ms` sets
`BENCH_WAIT_MS=1`.

| mode | build | clients | CPU % | RSS max MB | updates/s | tick mean us | tick p99 us |
|---|---|---|---|---|---|---|---|
| busy | dev | 1 | 97 | 196 | 94146 | 36.1 | 145 |
| busy | release | 1 | 97 | 223 | 110544 | 22.4 | 36 |
| busy | dev | 3 | 48 | 212 | 30411 | 90.5 | 3444 |
| busy | release | 3 | 47 | 242 | 36766 | 37.8 | 555 |
| wait1ms | dev | 1 | 4 | 19 | 760 | 38.3 | 132 |
| wait1ms | release | 1 | 4 | 15 | 761 | 25.6 | 46 |
| wait1ms | dev | 3 | 6 | 22 | 618 | 48.4 | 171 |
| wait1ms | release | 3 | 5 | 18 | 640 | 36.1 | 120 |

With 3 clients the browsers took most of the 4 vCPUs, so the busy server got
about half a core.  `remeasure (memory)` sampled resident memory every 2 s
for 180 s: with no client it stays at 26 to 28 MB; with one client and no
wait it grows by 1.9 MB/s (dev, about 26 bytes per update) and 2.4 MB/s
(release, about 30 bytes per update) and drops back to about 25 MB when the
game ends and the client reconnects; with `wait1ms` it stays at 16 to
20 MB.
