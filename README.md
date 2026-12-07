# nixpkgs: 2375 leaf packages built with strictDeps = true, compared with their cached builds

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

The fourth round of a strictDeps sweep of nixpkgs, after the third round on
branch `nixpkgs/2026-12-05-strictdeps-probe-r3`.  The candidates are packages
of nixpkgs-unstable 478c8314389e that no other package in the CI attribute
set uses directly, with at least six direct inputs, that do not set
strictDeps on master, staging or staging-next, whose file is not touched by
an open pull request that mentions strictDeps, and that are in
cache.nixos.org.  .NET and Haskell packages, GNOME Shell extensions, kernel
modules and very heavy builds were left out.

`strictdeps/probe.nix` builds each package with
`overrideAttrs { strictDeps = true; }` and compares it with the cached build:
the direct references of every output and the files of every output except
`debug`.  `strictdeps/run.sh <batch>` runs one batch of
`strictdeps/batches/` and records `same`, `diff`, `fail`, `timeout`,
`cmp-fail` or `unbuilt` in `results/status.tsv`, with the comparison reports
and the logs of failed builds in the `results-<batch>` artifact.  A strict
build that runs longer than 40 minutes counts as `timeout`.

## Runs

- 47527172614, the probe: all 60 jobs succeeded.  1264 same, 493 diff, 617
  fail, 1 cmp-fail.  About 40 of the failures were the 40 minute limit, which
  the status script missed (the "timed out" line names no derivation).
- Re-probe of the 30 remaining timeouts with one build per runner on four
  cores and no per-build limit below the job limit.
- Verification of the round 4 fixes with structuredAttrs (`structured:
  "true"`): 930 packages on yzhou216/nixpkgs commit ff51698761b8, 170 that
  need the round 2 qt hook changes on 096511bad916, and 88 shebang fixes of
  packages with dependents on 4f372b977cd4, on three systems.
