# nixpkgs: 1565 more packages built with strictDeps = true, compared with their cached builds

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

The third round of a strictDeps sweep of nixpkgs, after the second round on
branch `nixpkgs/2026-12-04-strictdeps-probe`.  The candidates are the stdenv
packages of nixpkgs-unstable 478c8314389e with one to four direct dependents
in the CI attribute set, that do not set strictDeps on master, staging or
staging-next, whose file is not touched by an open pull request that mentions
strictDeps, that were not probed in the earlier rounds, and that are in
cache.nixos.org.  Very heavy builds (Chromium, Ceph, Trilinos, VTK, Haskell
tools and a few more) were left out.

`strictdeps/probe.nix` builds each package with
`overrideAttrs { strictDeps = true; }` and compares it with the cached build:
the direct references of every output and the files of every output except
`debug`.  `strictdeps/run.sh <batch>` runs one batch of
`strictdeps/batches/` and records `same`, `diff`, `fail`, `cmp-fail` or
`unbuilt` in `results/status.tsv`, with the comparison reports and the logs
of failed builds in the `results-<batch>` artifact.  `strictdeps/results/`
still holds the outcome of the second round.

## Runs

Pending.
