<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: the Esperanto translation of #1226 merged into the strict CI stack, engraved from a cold start with the strict pages.yml of #1221

`mutopia-esperanto/tree` is a snapshot of a local merge of
MutopiaProject/MutopiaProject `strict-ci` (aad495bf8, the top of stack
1224 on master e47a25fe0) with `esperanto-translation` (0ba88861f, the head
of #1226).

`.github/workflows/mutopia-esperanto-strict.yml` is the workflow of
`mutopia/2026-12-21-integration-build` with the directory renamed.  It runs
the jobs of the strict `pages.yml` on `ubuntu-latest`, without caches or
the steps of GitHub Pages: sixteen `pieces` jobs run `make pack` on a shard
each, and `site` runs `make unpack`, `make site`, `make summary`, and
`make --keep-going check`.  `flake` runs `nix flake check` on
`ubuntu-latest` and `macos-latest`, as `check.yml` does.

| Run | Snapshot | Result |
|---|---|---|
| [51199358818](https://github.com/yzhou216/runner-sandbox/actions/runs/51199358818) | f6507978: strict-ci aad495bf8 merged with 0ba88861f | 2130 engraved, 0 failed.  `make --keep-going check` passed.  `nix flake check` passed on both systems, so the placeholder check of `site/haunt.scm` (88bfe9fac) passes on macOS with Esperanto text.  Every job succeeded. |

The run took 51 minutes, most of it waiting for runners.
