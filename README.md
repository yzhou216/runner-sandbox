<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nixpkgs: scan every structuredAttrs derivation on three systems for list and env regressions

Coverage check for the structuredAttrs fixes that followed
<https://github.com/NixOS/nixpkgs/pull/601678#pullrequestreview-6319547151>.
Fixes are on yzhou216/nixpkgs branches `structured-attrs-more` (master) and
`structured-attrs-more-npm`, `structured-attrs-more-tcl` and
`structured-attrs-more-hooks` (staging).  Builds of the earlier fixes are on
session branch `nixpkgs/2026-12-13-structured-attrs-more`.

Runner: `ubuntu-latest` with install-nix-action (Nix 2.36.0), evaluating
NixOS/nixpkgs d52a4ada7fbb for x86_64-linux, aarch64-linux and
aarch64-darwin, four shards each.

## Method

- `sas/list.nix` lists every derivation at a top-level attribute path or in
  a set marked `recurseForDerivations` (about 112,000 paths per system).
- `sas/scan.nix` checks the attributes of each one that has
  `__structuredAttrs = true`: list elements with whitespace (C1), quotes or
  `$` in argument lists (Q), upper-case attributes outside `env` (C3), list
  attributes expanded as `$name` in scripts (C4), and nested lists.
- `sas/run2.sh` instantiates every path and runs the same checks with
  `sas/check.jq` on every structured `.drv` in the closure, which also
  covers inner derivations such as fetchers and helper builds.

## Runs

- 49161817050: attribute scan, about 51,000 structured derivations per
  system.
- 49163044542: closure scan, failed on `drv!output` paths from texlive.
- 49164465762: closure scan, parsed nothing because Nix 2.36 moved the
  attributes from `env.__json` to `structuredAttrs`.
- 49166712454: closure scan, 645,596 distinct structured derivations,
  3,387 distinct findings.
- 49168746633: duplicate scan, cancelled.
- 49168746723: base and fixed builds of the two new fixes.  Both jobs show
  red because the last `grep` in `verify/run.sh` found no match; the
  evidence is complete.

## Outcome

New regressions found by the scans: docuseal web assets (`RAILS_ENV` and
`NODE_ENV` not exported), socalabs-sid source (`GIT_CONFIG_*` not exported,
so a fresh fetch fails on `git@github.com:` submodules), trackma (`preFixup`
list runs only its first wrapper).  Verification in 49168746723:

| Check | Base | Fixed |
| --- | --- | --- |
| socalabs-sid.src `--check` | fails cloning `git@github.com:FigBug/drowaudio.git` | succeeds, same hash |
| docuseal.docusealWeb | builds, 124 files, 27M | builds, 124 files, 27M |

Most other hits are intended single arguments (`CFLAGS=...`, cmake `-D`
values, Go `ldflags` joined with `[*]`), make references to exported
variables (`$(out)`, `$(CC)`), or literal `$out` in flags that `concatTo`
never expanded.  36 attribute paths do not evaluate on any system and were
not checked.
