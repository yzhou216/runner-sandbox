<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1191 (LullyJB/sceaux-2.26): engravings, variants, published MIDI, and strict CI check of the rebuilt commit series with LilyPond 2.26.0

Fix of <https://github.com/MutopiaProject/MutopiaProject/pull/1191>.  The
rebuilt series is in `mutopia-fix-1191/fix.bundle`, on top of
treewide/auto-beam 8f4fa9363 (at first f88e9d534, with the same piece
directories).  `jobs.json` names each job (the head, its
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
