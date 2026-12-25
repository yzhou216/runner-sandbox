<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1191 (LullyJB/sceaux-2.26): engravings, variants, published MIDI, and strict CI check of the rebuilt commit series with LilyPond 2.26.0

Fix of <https://github.com/MutopiaProject/MutopiaProject/pull/1191>.  The
rebuilt series is in `mutopia-fix-1191/fix.bundle`, on top of
treewide/auto-beam 2481ba23e (before run C, 8f4fa9363, and at first
f88e9d534, all with the same piece directories).  `jobs.json` names each job (the head, its
pieces, files it drops, patches of `patches/` applied to the head, the
locale, and the published MIDI archive to compare with); `engrave.sh`
engraves a job with the build of the tree on A4 and letter, runs a colored
second pass whose contacts `scan.py` measures and `classify.py` sorts, and
compares the MIDI notes with the published files.  The tools come from
mutopia/2026-12-24-review-1191.

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/51591595308>:
  engrave fix-1191-c bbd8fe596 on f88e9d534 (h05, h08, h22, h56s, h56a,
  h56b, h56c) and its variants.  All succeed.  The MIDI notes match the
  published files: 14/14, 52/52, 37/37, 91/91.  The check job passes
  make --keep-going check with LC_ALL=C.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51594946871>:
  rescan the colored PDFs of the first run.  `scan.py` now picks the font
  subset of each text span by glyph name or advance width.  Before, it took
  the outlines from one subset of a font with two on a page, which gave
  false lyric and title contacts.  Collisions at the head: LWV05 0, LWV08
  0, LWV22 90, LWV56 score 1101, LWV56 parts 1153.  With the staffStart
  placement: LWV22 1852, LWV56 6413.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51639166069>:
  check fix-1191-d 0025595d8, the series rebased onto 8f4fa9363, merged
  into strict-ci 4c9734611 with the 4 piece directories of the head:
  make --keep-going check 0.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51681854711>
  (run A, jobs a-*): round 2 tests on r2-h1 cdbbb19d9 on 8f4fa9363.
  `classify.py` now counts a bracket, brace, or square on staff lines as
  a collision; before, it classed the incipit staves touching the system
  bracket as normal.  Incipit alignment and padding back: 144 bracket
  contacts per paper in LWV22, 318 in the LWV56 score.  Each LWV22 blank
  markup line back: 2 insane-spring errors per paper.  v56-ab00 to
  v56-ab29 remove each of the 30 other autoBeaming settings of LWV56
  alone: only 10, 11, 13, 16, 17, 22, and 29 clear contacts.  v22-aurore
  and v22-nominimal lower nothing.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51684355607>
  (run B, jobs b-*): engrave r2-h2 1da550f65 on 8f4fa9363 and its
  variants; check job passes make --keep-going check with LC_ALL=C.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51720818466>
  (run C, jobs c-*): LWV22 and the LWV56 score at 3aa89ec23 on
  2481ba23e, which keeps the code of \staffStart that lowers the short
  instrument names.  LWV22: only the last page differs from run B (the
  date of the build); the LWV56 score: only the pages of
  EAKnymphesPsyche, with the same collisions.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51721947035>
  (run D, jobs d-*): engrave 3aa89ec23 on 2481ba23e and all variants of
  run B, with v22-noshort and v56-noshort-s.  All succeed.  MIDI notes
  match: 14/14, 52/52, 37/37, 91/91.  Collisions at the head: LWV05 0,
  LWV08 0, LWV22 87, LWV56 score 469, LWV56 parts 926; no slur or tie on
  a ledger line.  The check job merges 3aa89ec23 into strict-ci
  4c9734611 with the 4 piece directories of the head: make
  --keep-going check 0.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51725354376>
  (run E, job e-v56-nobreakbda-p): the basse continue part at 3aa89ec23
  without the 13 \noBreak of BDApsycheRoi/score-basse-continue.ily.
  No system runs past the right margin, where the head has two in A4
  (13.2 and 8.6 points on pages 30 and 31).  Same page counts, no
  compressed page.  Collisions: A4 211 in place of 206 through
  respacing, letter 212 as at the head.
