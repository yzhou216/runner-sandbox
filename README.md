<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Commit-by-commit review of MutopiaProject pull request 1183 at 7006bb9f9 with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1183>,
branch treewide/entries at 7006bb9f9 on treewide/pitch at 1b772e632, 16
commits, not restacked.  All jobs run on ubuntu-latest (GNU/Linux amd64) in
the Nix dev shell of the project, with LilyPond 2.26.0 and the build of each
state (build-aux/engrave-piece.sh), A4 and letter.  The scripts are in
`mutopia-review-1183c/`; geom.py, measure.py, compare.py, crops.py,
crops-all.sh, wrap.sh, and fmtcheck.sh come from
mutopia/2026-12-24-review-1182c.  srcdiff.py, mididiff.py, and pubcmp.py
ran locally on the downloaded reports.

## Runs

- 51639010610 <https://github.com/yzhou216/runner-sandbox/actions/runs/51639010610>:
  38 states (`mutopia-review-1183c/states-run1.json`): each piece at the
  base and at each commit that changes it, the variants k130-nocresc and
  k130-cresc on f6a31a395, op76n1-deprecated and op76n1-nocresc on
  62adfb99d, n5-v1only and n5-v2only on 62adfb99d, and 02694b481 and
  4deb21495 without point-and-click; nix fmt and lint-commits at each
  commit; published MIDI notes.  Success.
- 51645391390 <https://github.com/yzhou216/runner-sandbox/actions/runs/51645391390>:
  pages of the published PDFs and of the engraved heads, preview sizes.
  Success.
- 51645493061: cancelled (empty SHA in states.json).
- 51645546537 <https://github.com/yzhou216/runner-sandbox/actions/runs/51645546537>:
  40e0db390 with the two cresc definitions of defs.ly restored (k-defs).
  Success.

## Outcome

Every engraving, contact, MIDI, byte-identity, and nix fmt claim of the
commit messages holds at its own commit.  Message and description errors:

- e89c7119d says "the third c" of violin1-iii.ly:65 and "the third es" of
  violin2-iii.ly:61; in 9743e4379 the cresc was on the second c and the
  second es (the third note of the bar), where the commit puts it.
- 1423482b9 says "Of the 18 scores"; hallelujah-lys has 20 (Clarinet.ly
  and Trombone2.ly print no PDF).
- The description says "Violone e Cembalo" is past the paper on 20 pages
  in each paper size; in A4 the 20 first systems are on 19 pages
  (concerto-4.pdf page 23 holds two).
