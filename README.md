<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# rumdl: sentence ends inside emphasis, tests and cinq's Markdown

Checks the rumdl patch of rvben/rumdl#1041 (yzhou216/rumdl at
b435e8c60914a7bc16c8d58a919e543af5de42ba), which makes MD064's
`allow-sentence-double-space` and MD013's `reflow-sentence-double-space`
treat `.**`, `?_`, `!~~` and the like as sentence ends.

The workflow clones the fork at that commit on `ubuntu-latest`, installs
the pinned 1.100.0 toolchain, and runs `cargo fmt --check`, the clippy step
of `make lint`, and `cargo nextest run --profile ci`.  `samples/run.sh` then
formats `samples/input.md` with reflow and both double-space options,
compares it with `samples/expected.md`, checks that `check` is clean and a
second pass changes nothing, and does the same over every Markdown file of
cinq's master.

## Outcome

- Run 46361002920: format, clippy, and 17679 tests passed; the sample
  failed only because MD050 rewrote `__second!__` to `**second!**`.
- Run 46362288867 (after the sample used `**`): all green.  17679 tests
  passed, the sample matched, and cinq bcbc2b2ff came out unchanged with
  313 two-space sentence ends before and after, its check clean.
