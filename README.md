<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject pull request 1182 (treewide/other-1) with LilyPond 2.26.0

Fresh review of <https://github.com/MutopiaProject/MutopiaProject/pull/1182>
at ee4fb965e on treewide/syntax e5db2bfbf, restacked during the review as
9f79fcc0b on 36f9cc3f0 with the same 66 patches.  Runners: ubuntu-latest
(GNU/Linux amd64).  Workflow
`.github/workflows/mutopia-review-1182b.yml`, scripts in
`mutopia-review-1182b/`.

- Run 51532956353
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51532956353>:
  the base and every commit of each piece, the heads, and 38 variants, with
  point-and-click links; convert-ly and nix fmt reproduction; make check on
  strict-ci 547004955.  All jobs passed; v-don-brk was a broken variant.
- Run 51567915469
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51567915469>:
  107 single-construct variants (v2-*) of the head with their parents, and
  make check on strict-ci 945bd2136, which holds 9f79fcc0b.  All jobs
  passed.

Outcome: every piece engraves and the strict check passes, but the head
keeps problems that the pieces' own appearance code causes:
`system-system-spacing.basic-distance = #18` in the Sym9 part files (147 A4
and 120 Letter compressed part pages, 2 and 7 without it); `\stemDown` at
quart18 violin1-ii.ily:218 (v2-don-dir-3); `\fingerNoPad` at BWV1041
mov2-violin-solo.ily:28 (v2-bwv-fnp28); `\slurDown` at Chop-28-17.ly:158
(v2-cho-dir-4) and the stem directions at Chop-28-17.ly:317
(v2-cho-dir-13); `\slurDown` at doigter.ily:460 and prelude8.ly:42,
`\stemUp` at prelude1.ly:117, `\tieUp` at prelude4.ly:75, `\tieDown` at
prelude8.ly:136, and the `vspace` markup command of common.ily in
ArtDeToucherLeClavecin (v2-cou-*).  The commit messages of 082b89e87 and
c1439c860 misreport fingering contacts.
