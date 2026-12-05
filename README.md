# nixpkgs: builds of the strictDeps fixes, compared with their cached builds

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

Verification runs for the strictDeps sweep of nixpkgs, after the probes on
branches `nixpkgs/2026-12-04-strictdeps-probe` (round 2),
`nixpkgs/2026-12-05-strictdeps-probe-r3` and
`nixpkgs/2026-12-05-strictdeps-probe-r4`.  Each matrix entry of
`.github/workflows/nixpkgs-strictdeps-verify.yml` builds the packages of one
`strictdeps/verify/<batch>.txt` from a commit of the yzhou216/nixpkgs fork
that holds fixes, with `strictdeps/verify.nix`, and compares each with the
cached build of nixpkgs-unstable 478c8314389e.

## Runs

Pending.
