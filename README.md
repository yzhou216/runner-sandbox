<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of PR 1221 (strict CI), result job under injected failures and full nix build with make check

Review of MutopiaProject PR 1221 at 4c9734611, the top of stack 1224:
25de0cd71 (`.github/workflows: build every piece on pull requests and
require make check`) and 4c9734611 (`flake: run make check in the build of
every piece`).

## Job graph of pages.yml

`gen/stub.sh` writes a copy of the job graph of `pages.yml` at 4c9734611,
with the same `needs`, `if` conditions, concurrency, and `result` job, a
matrix of 4 shards instead of 16, and Nix, the caches, and GitHub Pages
replaced by `echo`.  Each workflow injects one failure.  All ran on a push
to this branch, so the master-only steps were skipped.

| Run | Injected failure | pieces | site | result |
|---|---|---|---|---|
| 51645603222 | `pack` of shard 3 fails | failure | skipped | failure (`PIECES=failure SITE=skipped`) |
| 51645603197 | shard 2 exceeds `timeout-minutes: 1` | cancelled | skipped | failure (`PIECES=cancelled SITE=skipped`) |
| 51645603151 | the make check step fails | success | failure, upload skipped | failure |

In every run the save and upload-pages steps and `deploy` were skipped.
A cancelled run was not stubbed: MutopiaProject run 51596506851 (the same
commit, cancelled by run 51596534226 through `cancel-in-progress`) shows
`result` failing with `PIECES=cancelled SITE=cancelled`.

## nix build of packages.default

Run 51645603092, `ubuntu-latest` (ubuntu26 20261214.36.1), 4 CPUs, Nix
2.36.1, nothing-but-nix v12:

- Derivations by `nix eval` at fbf9146fa, 25de0cd71, and 4c9734611 for
  x86_64-linux and aarch64-darwin (`drvs.txt` of the artifact):
  `checks.<system>.website` is identical at 25de0cd71 and 4c9734611 on both
  systems, and `doCheck` of `packages.<system>.default` goes from false to
  true.
- `nix build ./mutopia#default` at 4c9734611 passed in 5,216 s
  (`buildPhase` 1 h 26 min 40 s).  It engraved 2,134 pieces and 4 books,
  and its `checkPhase` ran
  `make -j4 ... prefix=$out VERBOSE=y check` with no output and status 0.
  `result/` is 1.4 GB.
