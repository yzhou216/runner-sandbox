<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1191 (LullyJB/sceaux-2.26): engravings, variants, published MIDI, and strict CI check of the rebuilt commit series with LilyPond 2.26.0

Fix of <https://github.com/MutopiaProject/MutopiaProject/pull/1191>.  The
rebuilt series is in `mutopia-fix-1191/fix.bundle`, on top of
treewide/auto-beam f88e9d534.  `jobs.json` names each job (the head, its
pieces, files it drops, patches of `patches/` applied to the head, the
locale, and the published MIDI archive to compare with); `engrave.sh`
engraves a job with the build of the tree on A4 and letter, runs a colored
second pass whose contacts `scan.py` measures and `classify.py` sorts, and
compares the MIDI notes with the published files.  The tools come from
mutopia/2026-12-24-review-1191.

## Runs

Pending.
