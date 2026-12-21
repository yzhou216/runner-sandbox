<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: final build of treewide/pitch (MutopiaProject#1185) after the fifth review, with master's build, variants, and a collision scan of every PDF

Final build of <https://github.com/MutopiaProject/MutopiaProject/pull/1185>
after the fixes of the review on `mutopia/2026-12-20-review-1185f`:
the 62 commits of `fix-1185f2` on master ced93cfb1, engraved with
LilyPond 2.26.0 and the build of master at ced93cfb1, compared with run
50652989524 of `mutopia/2026-12-20-review-1185f`, which engraved the
head before, 2b98cb87e, with the tooling of
<https://github.com/MutopiaProject/MutopiaProject/pull/1176> at
e76437c93.  All jobs run on `ubuntu-latest`.

## Files

- `mutopia-fix-1185f/ftp.diff`: the changes of the branch under ftp/,
  `git diff ced93cfb1 HEAD -- ftp`; nothing outside ftp/ differs, so
  ced93cfb1 with it applied has the tree of the head, 591e442ca.
- `mutopia-fix-1185f/variants.txt` and `mutopia-fix-1185f/variants/`:
  copies of the pieces that this revision changes, each with the code
  that it removes restored (`-v`, `-stems`), spring with ragged-bottom
  (`-rb`), and summer without it (`-norb`).
- `mutopia-fix-1185f/variants-scan.sh`: scans the pieces and the
  variants and compares their contacts with `cdiff.py` and `rows.py`.
- `mutopia-fix-1185f/pnc.sh`: point-and-click in master's
  `build-aux/engrave-piece.sh`, which also keeps the converted copy of
  each piece in `build/ly`.
- `mutopia-fix-1185f/midibytes.py`: compares the MIDI files of two
  engravings byte for byte.
- `mutopia-fix-1185f/scan.py`, `collide.py`, `rotscan.py`, `gaps.py`,
  `layout.py`, `compare.py`, `velocities.py`, `warnings.py`: as in
  `mutopia/2026-12-20-review-1185f`.

## Runs
