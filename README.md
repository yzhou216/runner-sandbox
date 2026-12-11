<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# milestone-2: client tile material palette against the client branch, measured in Firefox

`milestone-2/` is the snapshot from `milestone-2/2026-12-10-server` (server
and client implemented), the baseline.  `candidate/` holds the files that
differ in the candidate: `client/src/board.rs` from the `cleanup/client`
branch at f178630, which gives each redraw system a `Local` palette of one
`ColorMaterial` per tile color instead of adding a material for every
repainted tile.  The workflow copies `milestone-2/` to
`milestone-2-candidate/` and lays `candidate/` over it.  Both keep the
license of their project.  All jobs run on `ubuntu-24.04` with Firefox 161
and rustc 1.100.1, and restore the `milestone-2-ubuntu-24.04-` cache; both
snapshots build into `milestone-2/target`.

## Method

- Checks: `cargo fmt --check` and `cargo clippy -- -D warnings` in
  `client/` (wasm32) and `server/`, on the matrix's snapshot before it is
  instrumented.
- `instrument.sh` applies the same patch to both snapshots: it copies
  `probe.rs` into `client/src/`, adds its plugin to `build_app`, times
  `redraw_board` and both `redraw_side_board` systems, and counts the tiles
  `paint_tile` repaints.  The probe prints a `PROBE` line to the console
  each second: frames, time per frame in the main schedules (`main_ms`) and
  in the main schedules and the render app (`busy_ms`), redraw time, tiles
  painted, `ColorMaterial` assets alive, and material assets added and
  removed.  Firefox prints the console to stdout
  (`devtools.console.stdout.content`) with full-resolution
  `performance.now()` (`privacy.reduceTimerPrecision` off).
- `measure.sh` runs the server with the deterministic bag and one Firefox
  window under Xvfb at 1024x1080, records `session.mp4`, and plays a fixed
  script of about 140 s: game 1 clears a line, stacks six pieces and ends
  with Escape; game 2 moves a piece with hard drop off, clears a line, holds
  the I and swaps it back, and stacks pieces until the game is over; game 3
  moves a piece and ends with Escape; game 4 is shown after the reconnection.
  `cpu.py` reads the CPU time of the Firefox process tree from `/proc` at
  the start and end.  `cells.py` reads the main board, Next and Hold from
  each of the 54 screenshots.
- Runners in one matrix get different processors, so each job builds both
  clients and measures both on its machine, twice, in the order ABBA, and
  the two jobs start with different snapshots.  `summarize.py` prints each
  session and each snapshot's mean, range and change.

## Results (run 48717975118)

Means of two sessions per snapshot per machine, with the range:

| metric | Xeon 6975P-C baseline | Xeon candidate | change | EPYC 7763 baseline | EPYC candidate | change |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| busy ms/frame (wasm thread, main and render) | 4.62 (4.45 to 4.79) | 4.17 (4.15 to 4.18) | -9.8% | 7.25 (7.23 to 7.27) | 6.49 (6.38 to 6.60) | -10.5% |
| main schedules ms/frame | 1.53 | 1.48 | -3.4% | 2.14 | 2.09 | -2.1% |
| content process CPU ms/frame | 4.63 (4.43 to 4.82) | 4.20 (4.20 to 4.20) | -9.2% | 6.91 (6.87 to 6.95) | 6.33 (6.29 to 6.36) | -8.4% |
| frames per second | 34.1 | 35.2 | +3.2% | 22.3 | 22.5 | +0.9% |
| parent process CPU ms/frame | 67.9 | 66.6 | -1.9% | 103 | 104 | +0.3% |
| Firefox CPU s per s | 2.47 | 2.50 | +1.1% | 2.46 | 2.48 | +0.8% |
| `redraw_board` us/frame | 21.8 | 21.6 | -1.1% | 34.8 | 32.8 | -5.7% |
| both `redraw_side_board` us/frame | 4.34 | 4.17 | -3.7% | 6.98 | 6.93 | -0.8% |
| tiles painted per s | 12.1 | 12.1 | +0.2% | 11.7 | 11.7 | 0.0% |
| materials added per s | 12.1 | 0.12 | -99.0% | 11.7 | 0.11 | -99.1% |
| materials removed per s | 11.4 | 0 | -100% | 11.1 | 0 | -100% |
| materials alive, maximum | 148 | 22 | -85% | 138 | 22 | -84% |

- The parent process composites the page and runs WebGL in software
  (llvmpipe), which takes about 2.3 of the 4 processors and sets the frame
  rate; the content process runs the client.
- Run 48681474609 measured the baseline against itself on two machines
  (see Runs): busy time changed by +0.5% and +0.3%, content CPU per frame
  by -0.3% and -0.3%, parent CPU per frame by -1.6% and +3.5%.
- The redraw systems take about 0.5% of the busy time, so a run condition
  that skips them on frames without changes could save at most that much.
- Screenshots: in all six candidate sessions of runs 48716446273 and
  48717975118, every screenshot shows the same obstacles, Next piece and
  Hold piece as the baseline sessions of the same job.  The only
  differences are the active piece one row apart (gravity phase) and
  whether the client had reconnected yet after a game ended.  Pieces move,
  line clears redraw, Next and Hold update, the board, Next and Hold clear
  after the game is over and after Escape, and the new game shows only its
  first piece.

## Runs

- 48677020821: one snapshot per job.  The baseline ran on a Xeon 6975P-C
  and the candidate on an EPYC 7763, so times do not compare; materials
  added went from 11.5 to 0.1 per second.  `summarize.py` failed on the
  quoted console lines.
- 48681474609: both snapshots per job, but the second `cargo build` took
  the first snapshot's client as fresh (Cargo tracks a workspace member by
  its path inside the workspace), so all four sessions ran the baseline.
  It serves as an A/A comparison on an EPYC 9V74 and an EPYC 9V45.
- 48716446273: each snapshot's client sources are touched before its build.
  One pair per job, both on EPYC 7763: busy time -0.2% and -12.6%, content
  CPU per frame -1.2% and -7.9%.  fmt and clippy pass for both snapshots.
- 48717975118: ABBA on a Xeon 6975P-C, BAAB on an EPYC 7763 (table above).
  fmt and clippy pass for both snapshots.
