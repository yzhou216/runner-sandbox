<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject pull request 1180 at ee15466cd with LilyPond 2.26.0, commit by commit

Second fresh review of <https://github.com/MutopiaProject/MutopiaProject/pull/1180>,
branch treewide/other-2 at ee15466cdc07568c8a53fe9a8fbf17b8b95b9ec2 on
treewide/unfold-repeats at da3996558abee617f55b168df75504ed74edcdce, 61
commits, 12 piece directories.  Every job runs on ubuntu-latest (GNU/Linux
amd64) in the Nix dev shell of the state, with LilyPond 2.26.0 and
build-aux/engrave-piece.sh, for A4 and letter, once as the build of master
does and once with point-and-click links.  The scripts are in
`mutopia-review-1180b/`; `mkstates.py` writes `states.json` from the
commits and `variants.tsv`, and `patches/` holds the variants.


## Run 51591539213, commit 869daa3, run 1

<https://github.com/yzhou216/runner-sandbox/actions/runs/51591539213>:
81 engrave states (each of the 12 pieces at da3996558 and at each of the
61 commits, the 6 HWV370 page-break subsets of 8e85c4ad2, and the
horetzky56 variants hor56-v-vp and hor56-v-vc with the fermata written as
`\mark \markup \fermata`), compare, and reproduce; all 84 jobs succeed.

- Reproduce: convert-ly 2.26.0 and nix fmt on the parent of 2fc3e1d02,
  53ed6e200, 2eb9d481c, and ee15466cd give each tree except the hand
  edits that its message lists (554, 0, 2445, and 1279 bytes of diff).
- Every commit message matches its engravings except 2e80c36c8: without
  `doubleSlurs`, the single slur of bars 123 to 124 and of bars 125 to
  126 still touches the upper natural of the chord where it ends (A4
  page 5 (486.0, 762.7) 0.007 and page 6 (170.4, 144.0) 0.054 square
  points; letter page 6 (93.5, 139.7) 0.0003 and (242.4, 139.7) 0.077),
  against "no slur touches the naturals".  The description puts these
  naturals in bars 123 and 125; the printed bar numbers put them at the
  start of bars 124 and 126.
- No commit changes a MIDI note; no MIDI file differs except the renames
  of 71615fb6b and ef93dc3fc.  53ed6e200 changes only the sources.
- HWV370: none of the 6 page-break subsets changes a contact of
  8e85c4ad2; the letter sharp on the tie stays in each.
- horetzky56: hor56-v-vp has the f of bar 1 on the staff and the bar
  line and the f of bar 19 on the staff line; hor56-v-vc has no contact.
- Head (ee15466cd): contacts, gaps, warnings, and over-full systems
  match the lists of the description, apart from the bar numbers above;
  no ink outside a page.

## Run 51595895280, commit 0f6c930, run 2

<https://github.com/yzhou216/runner-sandbox/actions/runs/51595895280>:
`ONLY` set to pict-15-2176763 and pict-v-tupup, which removes the
`\tupletUp` of `menoUpper` in great-gate-meno.ily at 2176763dc.  All jobs
succeed.  The PDF and MIDI files of the variant are byte for byte those
of 2176763dc; only the sources differ.  The code has no effect.
