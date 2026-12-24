<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1189 (35 pieces with Guile errors to LilyPond 2.26): engravings for the fixes of the first review

Engravings with LilyPond 2.26.0 and the build of the branch, on both
papers, in the C locale, for the fixes of the first review of
<https://github.com/MutopiaProject/MutopiaProject/pull/1189>.  The
branch was pushed as 575dd1037 on treewide/sceaux-2.26 819da0de1.

- mutopia-fix-1189a/common: run-variant.sh, which applies the patches
  of a job to a commit of the project and engraves its pieces, and the
  measurement scripts.
- mutopia-fix-1189a/bwv36, clementi, misc, porpora: investigations of
  single pieces, with variants:
  - bwv36: runs 51171577506 and 51221876239
  - clementi: runs 51221835782, 51223875949, 51269193866, 51271955641
  - misc: runs 51221355569, 51223189562, 51268279671, 51269481965,
    51271038340
  - porpora: runs 51222797893 and 51268432056
- mutopia-fix-1189a/v1: round 1 of the rewritten branch, with a variant
  for each removed setting (run 51329511908).
- mutopia-fix-1189a/v2: round 2, the 35 pieces at 9f7a84496, which has
  the commits of 575dd1037 on the earlier base 871e9cc50, and the strict
  CI check on a merge into strict-ci f5149dc9d (run 51384869905).  The
  check passes.
- mutopia-fix-1189a/v3: round 3 (run 51497755773).  The Clementi
  directory of 903231a3a (before) and of da32ec27d (after, with the
  pickups and partial bars written as \partial) on adc5a9c23, with the
  contact candidates of collide.py; two instrument name variants of
  after (the \hspace of \paragraph restored in p1-14, and the indent
  settings of three inline scores removed); and the strict CI check of
  the tree of da32ec27d on a merge into strict-ci 547004955.  All pass.

The branch mutopia/2026-12-23-fix-1189a-collect holds the text evidence
of runs 51384869905 and 50972652363, copied by a workflow of its own
(run 51423693550), as the GitHub CLI could not download artifacts here.
