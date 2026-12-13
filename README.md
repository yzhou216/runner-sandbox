# nixpkgs: sv2 re-verify of erlang, qt6.qtbase, graphviz and pyside6 from the updated strictDeps staging series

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

- 47513566422: the qt5 wrapQtAppsHook qtwayland fix (commit 8bec7e70a880),
  with strictDeps re-enabled in lomiri-ui-toolkit and lazarus, on x86_64-linux
  and aarch64-linux.  lazarus-qt5 matches; lomiri-ui-toolkit,
  lomiri-clock-app and lomiri-calculator-app only lose `qttools-5.15.19-bin`,
  the Designer plugin directory of a build tool.
- Shebang audit: 44 packages whose probe matched but whose cached build has
  bash shebangs while bash is not a direct host input, built again with
  `overrideAttrs { strictDeps = true; }` (`override: "true"`) to compare the
  shebang lines that the reference comparison cannot see.
- 47557189622: 24 of the 44 have unpatched shebangs under strictDeps (fixed in
  round 4 by an agent).
- Shebang recheck of 45 round 2 fixes picked for the first pull requests, on
  commit d4b4ed0a60a9 (round 2 fixes and variants).
- 47611770553: no shebang differences in any built package; 13 expected
  diffs, 5 unbuilt (one batch hit its time limit).
- structuredAttrs check: the 66 packages of the 21 open pull requests, built
  with `__structuredAttrs = true` on top of their strictDeps fixes
  (commit 3256ee39ac82, `structured: "true"`), on three systems; macOS uses
  `sandbox = relaxed`.
- 47694558783: no new differences from structuredAttrs (the remaining ones
  are accepted strictDeps leaks; unbuilt or failed only where a batch hit its
  time limit, all matching on the other systems).
- Config scripts of libraries patched with `patchShebangs --build` instead of
  bash in buildInputs (review on NixOS/nixpkgs#598341), commit 5ebb46461ebf.
- 48981807092: staging-series-56 (the held strictDeps fixes rebased on
  staging 98156dbbed25, groups B to M; group A changes stdenv and is left
  out).  Each tree is nixpkgs-unstable 478c8314389e with some of the series
  diffs applied, kept in `strictdeps/trees/sv1-<tree>.diff` and applied by
  `strictdeps/verify.sh` (`tree: "patch:sv1-<tree>"`), so no fork commit is
  needed.  The commits are split over 16 trees so that no package in a batch
  rebuilds another tree commit's package (jemalloc rebuilds rustc, avahi
  rebuilds cups).  30 jobs (x86_64-linux 12, aarch64-linux 12,
  aarch64-darwin 6), 254 rows, `structured: "false"`; the GHC 9.10.3 job
  uses 4 cores.

## sv2 (2026-12-13)

Run 49093899275: 8 jobs (x86_64-linux 3, aarch64-linux 3, aarch64-darwin 2) built erlang, beam27Packages.erlang, beamPackages.elixir, qt6.qtbase, graphviz, graphviz-nox and pyside6 from `strictdeps/trees/sv2-*.diff` on 478c8314389e and compared them with the cached builds.  All jobs succeeded: erlang, beam27Packages.erlang, graphviz, graphviz-nox and pyside6 same; beamPackages.elixir same (Darwin: elixir self path only); qt6.qtbase differs only by bash shebangs and the bash reference.
