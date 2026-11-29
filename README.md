<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# cinq: technical debt metrics of 0.1.8 on runners

Measures the snapshot of cinq under `cinq/` (bcbc2b2ff) with
`.github/workflows/cinq-debt-metrics.yml`: clippy lints, function length and
cognitive complexity, line coverage, supply chain, duplication, flaky and slow
tests, and native tests on Windows.  The workflow restores the round's warm
cache, takes tools from Nixpkgs through the flake's pinned inputs, and uploads
each job's output as an artifact.

| Run | Runners | Outcome |
| --- | --- | --- |
| 46257535387 | ubuntu-latest x5, windows-latest | green; coverage step failed on conflicting flags, fixed |
| 46258795383 | ubuntu-latest x5, windows-latest | coverage, loose clone search, and Windows measured |
| 46259810917 | ubuntu-latest x5 | final, adds the floor-threshold lint pass |

- Lints: 10 functions over 60 lines, none over complexity 15 (maximum 12);
  1,194 unique pedantic and nursery diagnostics, mostly `use_self`.
- Coverage: 80.0% of lines with cargo-llvm-cov and LLVM 23; `front/view` 51%.
- Supply chain: no vulnerabilities, 3 warnings (paste, ttf-parser, lru), 6
  outdated direct dependencies, 21 duplicated crates.
- Duplication: 0.07% at 70 tokens, 1.81% at 30 tokens.
- Tests: 15 nextest runs, 1,539 passed every time, no flaky test.
- Windows: 1,526 passed, 0 failed.

The Windows job runs only when the commit message holds `[windows]`.
