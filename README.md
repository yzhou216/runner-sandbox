<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject pull request 1183 at 3541cb1b8 with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1183>,
branch treewide/entries at 3541cb1b86ff9532e145c0e9e90565157ece4aa5 on
treewide/pitch at bf927fe0eb6c1c590b7e50265388605ff207ac12, 8 commits.
During the review the branch was restacked to
610f5e9ea1c06c575a86bc528bdca0b876f2564c on treewide/pitch at
100f18c719dd2ef62fc9a62ef6a0d9d72eb2ee90, with the same patch-ids and
messages and the same files of the four pieces.  Run 3 checks out the
restacked commits.

The workflow is .github/workflows/mutopia-review-1183.yml, and its
scripts, states, and variant patches are in mutopia-review-1183/.

## Runs

- 51539746425: run 1, every base and commit state and the variants
  k130-nocresc, op76n1-nocresc, and k130-origcresc, A4 and letter.
- 51543738213: run 2, reuses the PDFs of run 1, measures again with
  smf.py, and engraves the appearance-code variants k130-noapp,
  hallelujah-noapp, op76-n1-noapp to op76-n6-noapp, vivaldi-figs, and
  op76n1-deprecated; contact sheets, edges, and the published files.
- Run 3: the narrow variants k130-trio, op76-n5-slurdown, and
  k130-crescdefs, and the page counts of the published files.
