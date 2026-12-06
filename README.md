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

- 47511162931, the probe: all 40 jobs succeeded.  1236 same, 172 diff,
  157 fail.
- Verification of the fixes (yzhou216/nixpkgs commit ae16c4d3f15b, and
  ee6fdd794d20 with the round 2 qt hook changes for the 20 packages that need
  them) with `strictdeps/verify.sh`, on three systems; it also compares the
  shebangs of executables.
- 47557694342: x86_64-linux 283 same, 34 diff, 5 fail, 3 cmp-fail, 6 unbuilt;
  aarch64-linux 228 same, 31 diff, 4 fail (batch 7 lost its runner);
  aarch64-darwin all unbuilt, since the unifdef fix rebuilds the Darwin stdenv
  bootstrap (939 derivations).
- Recheck: Darwin on 4b76c933601a (the fixes without unifdef), the lost
  aarch64-linux batch, and a shebang audit of 88 more probed packages.
