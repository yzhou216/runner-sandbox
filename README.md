<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: full build of the repo-cleanup branch with the steps of pages.yml

The workflow `mutopia-repo-cleanup.yml` checks out the `repo-cleanup`
branch of yzhou216/MutopiaProject at a1d0c6a5d, which is stacked on
`build-system`, and runs the steps of its `pages.yml` without the
deployment: 16 shard jobs that run `make prune` and `make pack` with
`SHARD` taken from `strategy.job-total`, and a site job that runs
`make unpack`, `make site`, `make summary`, and `make check`.  The cache
of `pages.yml` is only restored, to check its key.  The site job then
checks that the instrument and style indexes link each page once and that
the Piano page lists every piece of the catalog with Piano.

## Runners

`ubuntu-latest` for all 17 jobs.

## Outcome

Run 49224096389 succeeded in 11 minutes, from a cold cache:

- Each shard job printed `SHARD=K/16` from the environment, and
  `make help` showed the same value.
- 1,733 of 2,123 pieces engraved and 390 failed, the same pieces as the
  nix build of run 49192166488.  `make check` failed on the 390, as
  expected.
- The instrument and style indexes link each page once, and the Piano page
  lists 551 pieces, as the catalog does.  Before the branch, the Piano
  page listed 2.
- Against the catalog of run 49192166488, the instruments of 41 pieces and
  the style of 1 piece changed, as the branch intends.  The names of 6
  composers changed with `composers.toml`, and the sizes of 146 pieces
  changed with the later font configuration of `build-system`.  The
  `metre` of the 10 pieces of CzernyC/O840 holds a printed music
  expression with the path of the scratch directory, so it differs on
  every build.

The `evidence` artifact holds the catalog, the logs of `make site` and
`make check`, and the pages without `ftp/` and `pagefind/`.
