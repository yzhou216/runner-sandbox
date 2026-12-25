# Review of MutopiaProject pull request 1182 at 86aa1bb09, head first

Fresh review of MutopiaProject/MutopiaProject#1182 (treewide/other-1), 86
commits f33528d69..86aa1bb09, under the rules of 2026-12-25 (direct causes
only; slurs, ties, and tuplet-bracket hooks on ledger lines count).
Scripts taken from mutopia/2026-12-25-review-1178d; `reproduce.sh` added.
All jobs on ubuntu-latest with LilyPond 2.26.0 of the flake of each commit,
point-and-click on.

## Runs

- Run 51709077443: the 13 pieces at 86aa1bb09, A4 and letter, with the
  MIDI files compared with those of mutopiaproject.org, and the
  reproduce job for e104ad8ce and 46571bdd5.  All engrave; reproduce
  passes but for the hand edits the messages list.
- Run 51713214206: the heads of minuit_chretiens, BWV1041, Chop-28-17,
  Bach-Duet3, hwv361, quart18, and Coriolan with 41 variants of 86aa1bb09
  (patches/), each removing one piece of appearance code to test whether
  it directly causes a contact or a compressed page.  `render.py` renders
  the pages of `pages.txt`; `midipub.py` now reads key signatures beyond
  7 sharps and prints the most common duration ratios.  Results: the
  `\posScriptD` and `\tupletUp` of BWV1041 mov2:53 (bw-psd, bw-tu) and
  the `\stemDown` of Chop-28-17.ly:178 (c-178) act on touching objects;
  the staff size and the margins of HWV361-score.ly lower the compressed
  A4 score pages from 2 to 0 (h-ss, h-sp); the other variants clear no
  contact and lower no count.
- Run 51719530737: 68 variants of 86aa1bb09 and 84940f177 with their
  parents and the heads of Sym9 and lvb_sonate_111_1: narrower
  minuit_chretiens variants, each page break of the quart18 parts and
  the -iii movements, the page breaks and staff sizes around the
  compressed Sym9 part pages, the `_` text directions of quart18 and
  Coriolan, fingering directions of ArtDeToucherLeClavecin, and hwv361
  at 84940f177.  Results: 8 single page breaks of the quart18 parts and
  8 of the Sym9 parts, and the staff size of woods.ly, lower the count
  of compressed pages of a part; the marcato directions of
  brass.notesF.ily:695 and 780 (s-mc) cause 9 contacts in each size; in
  the tree with `\stemUp` at prelude4.ly:64 (k-fix0), the `\tieUp` of
  prelude4.ly:67 causes a contact (k-fix2) and the removed `\tieDown`
  changes nothing (k-fix1); the other variants clear no contact.
- Run 51724205451: the hwv361 breaks of the fourth movement and the
  size of the violin staff of the score, the remaining page settings of
  the Sym9 parts, the qualifying quart18 and Sym9 page breaks removed
  together, and the heads of Czerny_Op_821_No_019 and vanduyse6 for
  their MIDI duration ratios.  Results: the reduced violin staff of
  HWV361-score.ly (h-vss, h-vss4) lowers the compressed A4 score pages
  from 2 to 0 with none in Letter; no break of the fourth movement
  lowers a count.  `score-markup-spacing` of woods.ly, brass.ly, and
  percussion.ly (s-wsms, s-bsms, s-psms) lowers the counts of the
  oboe, tenor trombone, and timpani parts with no count rising;
  `system-count` of percussion.ly and `ragged-last-bottom` of
  Mvt4_conFuoco.ly change nothing.  The 8 quart18 breaks together
  (q-allbrk) give A4 violin1 0 and Letter viola 4, violin2 1, cello 2,
  with A4 viola and violin2 one higher; the 8 Sym9 breaks together
  (s-allbrk) clear Oboe2, TenorTrombone, and Timpani.  Czerny has 102
  of 165 notes halved, vanduyse6 99 of 1290 notes of other length.
  The three parents match those of run 51719530737.

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->
