<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject 1182: engrave each commit of the fix round with LilyPond 2.26.0

Pull request <https://github.com/MutopiaProject/MutopiaProject/pull/1182>,
branch treewide/other-1, based on treewide/syntax at e5db2bfbf.  The
commits come in as `mutopia-fix-1182i/wip.bundle`; `states.json` maps each
state to its commit of 9013b4ce3 (of 499c41749 at 3a90292), piece, and
parent state, and `variants/` holds the patches of the variants.  Each
job engraves one state with build-aux/engrave-piece.sh of treewide/syntax
and LilyPond 2.26.0 and uploads the warnings, the MIDI note events, the
pages rendered at 50 dpi, the contacts between objects (`geom.py`), and
their bars and curve kinds from a second build with point-and-click
(`links.py`).

All jobs ran on ubuntu-latest.

- Run 51499404039
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51499404039>,
  at 3a90292: success, 80 jobs.  Every state of 499c41749 and the variants
  of `variants/`; a strict job, `make --keep-going check` of the 14 pieces
  on strict-ci at 547004955, passes; a reproduce job shows that convert-ly
  2.26.0 and nix fmt give the update commits but for the hand edits that
  their messages list.
- Run 51508759014
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51508759014>,
  at e2e9355: success, 7 jobs, the strict job skipped.  States bwv-1,
  bwv-2u, and bwv-3 of 9013b4ce3, in which the removal of the
  `\scriptUnderSlur` of BWV1041 comes before the removal of
  page-break-permission, and nix fmt at each of the 65 commits, which
  changes nothing.

The pushed head 94bc4a414 has, commit by commit, the trees of 9013b4ce3;
only the commit messages differ.
