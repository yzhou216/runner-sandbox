<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# tml: each Meta Lisp fuzz target fuzzed for an hour on ubuntu-latest

The Meta Lisp snapshot in `tml/` is fuzzed with its flake's fuzz app,
`nix run .#fuzz -- <target> -max_total_time=3600`, one job per target on
`ubuntu-latest`.  The app works from the top of its git repository, so each job
copies the snapshot to a directory of its own and makes it a repository first.
Each job uploads the log, any crash inputs and the grown corpus.

| Run | Snapshot | Target | Inputs in an hour | Peak memory | Result |
|---|---|---|---|---|---|
| 47294535102 | da54dfd | read-kernel | 7,590,074 | 42 MB | no failure |
| 47294535102 | da54dfd | read-standard | 5,831,419 | 54 MB | no failure |
| 47294535102 | da54dfd | format-idempotent | 616,201 | 160 MB | no failure |
| 47294535102 | da54dfd | parse-standard | | | SIGSEGV after a few minutes, no crash input saved |
| 47304170155 | 2bf3286 | parse-standard | 284,399 | 72 MB | no failure |

## Notes

- The `parse-standard` failure was most likely a stack overflow, though no
  input was saved to confirm it: the target expanded its input on libFuzzer's
  thread, whose 8 MB stack holds about 2,000 levels of nesting, which an input
  of 7,892 bytes can reach, and a handler running on an overflowed stack cannot
  save the input.  Snapshot e92c078 runs every check on a thread with the 1 GiB
  stack that `mlisp` gives the compiler; the fixed binaries handle 3,900 levels
  locally, and the rerun on a later snapshot passed.
- Inputs grew to libFuzzer's default limit of about 7.9 KB; the corpora started
  from the 276 seeds that the project's seed script makes.
