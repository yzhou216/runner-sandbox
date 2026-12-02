<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Frames of the main window of cinq on 1000 and 5000 cues, before and after nine cuts

Session of 2026-12-02 on ubuntu-latest.  `perf/frames.sh` runs a cinq built with
a timing wrapper at the root of its window (a scratch commit that is not part
of the cuts: `trees/*/src/front/timed.rs`) in headless sway, on a show of 1000 or
5000 cues made by `perf/make-show.sh`, through four phases of about 12 s each:
idle, typing (a search and 40 `j` and `k`), a chain of cues playing (about
725 running cues in 1000, 4,700 in 5000), and typing while it plays.  `perf
record` samples the interface thread in each.  `perf/summary.sh` turns the log
into medians.

- Run 46904356874 and 46909687196: the first builds, which failed on a shared
  cargo registry and the cache of it.  The package of the flake with symbols
  built in run 46912414895.
- Run 46925672818: trees `base`, `base2`, `c2`, `c3`, `c4`, `c5` (failed to fetch
  a store path from the cache, `HTTP error 416`), `c6`.
- Run 46934678497: trees `base3`, `c5`, `c7`.  Run 46935810091: tree `c9`.
- `results/<tree>/summary-<cues>.txt` holds the medians of each phase, and
  `results/perf/` the profiles of the base and of `c9` at 5000 cues.

The runners differ from each other by 30 percent or more (three runs of the
base tree: 10.3, 11.6, and 15.5 ms for the typing frame of 5000 cues), so that
only the large changes show in the medians; the profiles say the rest.
