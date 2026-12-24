<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject 1182: engrave each commit of the fix round with LilyPond 2.26.0

Pull request <https://github.com/MutopiaProject/MutopiaProject/pull/1182>,
branch treewide/other-1, based on treewide/syntax at e5db2bfbf.  The
commits come in as `mutopia-fix-1182i/wip.bundle`; `states.json` maps each
state to its commit of c424dff24 (of 499c41749 at 3a90292, of 9013b4ce3
at e2e9355, and of 898c82b6e at c1abc48), piece, and parent state, and
`variants/` holds the patches of the variants.  Each job engraves one
state with build-aux/engrave-piece.sh of treewide/syntax and LilyPond
2.26.0 and uploads the warnings, the MIDI note events, the pages rendered
at 50 dpi, the contacts between objects (`geom.py`), and their bars and
curve kinds from a second build with point-and-click (`links.py`).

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
- Run 51518227011
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51518227011>,
  at c1abc48: success.  minuit_chretiens min-3 to min-13 of 898c82b6e,
  which adds the commit that writes `\voiceOne` for the `\stemUp` of zza
  after min-3; Bach-Duet3 duet-2 with variants without each paper and
  layout setting; BWV1041 bwv-11 with variants without forced breaks; the
  strict job for minuit_chretiens and Bach-Duet3, which passes; nix fmt at
  each of the 66 commits, which changes nothing.
- Run 51520496100
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51520496100>,
  at fbd5e5d: success.  minuit_chretiens min-10 to min-12 of c424dff24,
  which drops the removal of the `\slurUp` of bar 27, and Bach-Duet3
  duet-2 and duet-3, without page-count; the strict job for both pieces,
  which passes; nix fmt at each of the 66 commits, which changes nothing.
- Run 51524501630
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51524501630>,
  at c875f49: success after a rerun of the compare job, which had failed
  on a timeout of the download of nixpkgs.  BWV1041 bwv-2u to bwv-11 of
  0b11c595c, whose bwv-3 removes the whole manual layout: the
  line-break-permission and page-break-permission overrides, every
  `\mbreak` and `\mPageBreak`, and their definitions; variants
  v-bwv2u-pbp and v-bwv2u-mpb at bwv-2u and the six variants of dropped
  overrides at the head; the strict job for BWV1041, which passes; nix
  fmt at each of the 66 commits, which changes nothing.

- Run 51592835453
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51592835453>,
  at 4c56a58: success, 55 jobs.  The sixth round, restacked on
  treewide/syntax at 36f9cc3f0, from f2bb458c7: minuit_chretiens m6-3 to
  m6-13, BWV1041 b6-2u and b6-full with variants of the manual layout,
  Chop-28-17 c6-C1 and c6-C0 with variants of the slurs of bar 73 and of
  slurs A, H, and I, variants of ArtDeToucherLeClavecin, quart18 q6-0 to
  q6-2, and Sym9 s6-C with variants v-s6-A, v-s6-B, and v-s6-D; the strict
  and reproduce jobs pass.
- Run 51636498203
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51636498203>,
  at ad03170: success, 39 jobs.  From 2a36b67b4: BWV1041 b6-4 to b6-13,
  Chop-28-17 c6-5, c6-6, c6-9, and c6-10, ArtDeToucherLeClavecin k6-4 to
  k6-21, and three variants of prelude 4; the strict job for the six
  pieces of the round and the reproduce job pass.
- Run 51639878010
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51639878010>,
  at 0ef8ba3: success, 14 jobs.  From b3d299ad3, restacked on
  treewide/syntax at f33528d69, with a commit that removes a `\tieDown`
  of prelude 4: ArtDeToucherLeClavecin k7-1 to k7-10; the strict and
  reproduce jobs pass, and nix fmt changes nothing at each of the 86
  commits.
- Run 51644320121
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51644320121>,
  at b9b6922: success, 24 jobs.  From d8cca098e, in which two commits also
  remove a blank line: BWV1041 b7-5 to b7-13 and ArtDeToucherLeClavecin
  k8-0 to k8-10; the strict and reproduce jobs pass, and nix fmt changes
  nothing at each of the 86 commits.

`mutopia-fix-1182i/contacts-sym9.md` lists the contacts of Sym9 at
v-s6-D, the tree of the head, by paper size, kind, and page.

The pushed head 5b20c4bac has, commit by commit, the trees of c424dff24;
only the commit messages differ.  The pushed head ee4fb965e has the trees
of 0b11c595c.  The pushed head 86aa1bb09 has the trees of d8cca098e.
