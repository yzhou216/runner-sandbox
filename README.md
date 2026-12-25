<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Fifth fix round of MutopiaProject pull request 1220: tuplet spans kept, with LilyPond 2.26.0

Fix round of <https://github.com/MutopiaProject/MutopiaProject/pull/1220>
under the rules of 2026-12-25 and the coordinator's cases up to 15:00Z:
`\tupletSpan` is notation and stays, so the two commits that removed it
are dropped and the update of autumn writes `\tupletSpan 8`; a page is
compressed where facing outer staff lines of two staves of one system
are less than 5 staff spaces apart, or of two systems less than 8, by
more than 0.02.  The commits are not pushed to MutopiaProject:
`mutopia-fix-1220/fix1220.bundle` holds them on master 6cf8b654c, as
`refs/heads/tmp-fix1220-bundle` at 0e36a63b7.  The messages were
reworded afterwards to cite the final run; every commit keeps its tree,
and the head with the final messages is 7970bea09, on f73fd8005 of pull
request 1218.  All jobs run on ubuntu-latest (GNU/Linux amd64) in the
Nix dev shell of the project, with LilyPond 2.26.0.

## Runs

- 51762951497
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51762951497>:
  failure.  The measuring step built mupdf 1.28.5 from unpinned nixpkgs,
  which failed; nothing was measured.
- 51795520877
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51795520877>:
  success, 53 states.  The measuring tools use the nixpkgs of the
  project's `flake.lock`.  The chain: each commit that changes a piece
  and its parent, the commits before each update with the update
  applied (rialto-0, rialto-1, rialto-h, autumn-0 to autumn-6,
  autumn-h), the variants of the code that stays (rialto-hb, autumn-hh,
  autumn-hk, autumn-hm, autumn-hl, autumn-hd, autumn-hf, autumn-ho,
  autumn-hp, autumn-0k), the five pieces whose headers change at master,
  parent, and commit, and KV594 and REMIX_AE_I with the changes of #1180
  and #1185.
- 51800578946
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51800578946>:
  success.  autumn-h again, with the same results, and autumn-hj, the
  four settings of the movement 2 sonnet removed together: the first
  system of movement 2 then ends 108.39 pt past the right margin of the
  A4 score and 107.62 pt past that of the A4 solo part.

## Outcome

- rialto_ripples and autumn engrave at the head without warnings, with
  68 and 97 collisions, and pass every catalog check.  Every state of a
  piece has the MIDI notes of the others and of the old site.
- The update commits reproduce with convert-ly and `ly reformat` except
  for their hand edits, `nix fmt` changes nothing at any commit, and
  `lint-commits` passes.
- At the head the first system of the second movement of autumn ends
  2.45 pt past the right margin of the A4 score and 1.68 pt past that of
  the A4 solo part, where LilyPond extends it to the end of the sonnet
  line above it.  No setting of that sonnet, removed alone or all
  together, brings it inside the margin.
