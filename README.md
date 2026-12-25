<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Fourth fix round of MutopiaProject pull request 1220: direct causes only, with LilyPond 2.26.0

Fix round of <https://github.com/MutopiaProject/MutopiaProject/pull/1220>
under the rules of 2026-12-25: a layout commit removes only code that
directly causes a problem, and slurs and ties on ledger lines count as
collisions.  The commits are not pushed to MutopiaProject:
`mutopia-fix-1220/fix1220.bundle` holds them on master d3de81b29, as
`refs/heads/tmp-fix1220-bundle` at d660017df.  The messages were
reworded afterwards to cite the final run; every commit keeps its tree,
and the head with the final messages is 9dddf4daf.  All jobs run on
ubuntu-latest (GNU/Linux amd64) in the Nix dev shell of the project, with
LilyPond 2.26.0.

## Runs

- 51720560503
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51720560503>:
  the variants on the trees of the round-3 head; superseded by the next
  run.
- 51720902487
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51720902487>:
  success.  The same variants, and the manual beams of bar 50 of the
  first movement of autumn removed.
- 51724375714
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51724375714>:
  cancelled for the next run.
- 51724652019
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51724652019>:
  success, 55 jobs.  The final chain: each commit that changes a piece
  and its parent, the commits before each update with the update
  applied (rialto-0, rialto-1, rialto-h, autumn-0 to autumn-8,
  autumn-h), the variants of the code that stays (rialto-hb, autumn-hh,
  autumn-hk, autumn-hm, autumn-0k), the five pieces whose headers change
  at master, parent, and commit, and KV594 and REMIX_AE_I with the
  changes of #1180 and #1185.  classify.py leaves out the joint of a
  tuplet bracket's hook and its own line, and counts a slur or tie on a
  ledger line.

## Outcome

- rialto_ripples and autumn engrave at the head without warnings, with
  68 and 22 collisions, and pass every catalog check.  Every state of a
  piece has the MIDI notes of the others and of the old site.
- The update commits reproduce with convert-ly and `ly reformat` except
  for their hand edits, `nix fmt` changes nothing at any commit, and
  `lint-commits` passes.
- At the head the first system of the second movement of autumn ends
  2.45 pt past the right margin of the A4 score and 1.68 pt past that of
  the A4 solo part, where LilyPond extends it to the end of the sonnet
  line above it.
