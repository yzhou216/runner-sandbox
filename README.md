<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: final build of treewide/pitch (MutopiaProject#1185) after the fifth review, with master's build, variants, and a collision scan of every PDF

Final build of <https://github.com/MutopiaProject/MutopiaProject/pull/1185>
after the fixes of the review on `mutopia/2026-12-20-review-1185f`,
engraved with LilyPond 2.26.0 and the build of master, and compared
with run 50652989524 of `mutopia/2026-12-20-review-1185f`, which
engraved the head before, 2b98cb87e, with the tooling of
<https://github.com/MutopiaProject/MutopiaProject/pull/1176> at
e76437c93.  The pull request's head is 0aa92e5fc, 63 commits on master
dc08d79ce.  All jobs run on `ubuntu-latest`.

## Files

- `mutopia-fix-1185f/ftp.diff`: the changes of the branch under ftp/,
  `git diff dc08d79ce 0aa92e5fc -- ftp`, the same byte for byte as
  `git diff 3484351eb 96fe2660a -- ftp`; nothing outside ftp/ differs,
  so master with it applied has the tree of the head.
- `mutopia-fix-1185f/entries.diff`: the files that
  <https://github.com/MutopiaProject/MutopiaProject/pull/1183> adds for
  the three editions of Nicolas Sceaux, d67c818f4, bb82144fb, and
  e497b951e of `treewide/entries` at efb77084e, as a diff on the head.
- `mutopia-fix-1185f/variants.txt` and `mutopia-fix-1185f/variants/`:
  copies of the pieces that this revision changes, each with the code
  that it removes restored (`-v`, `-stems`), spring with ragged-bottom
  (`-rb`), and summer without it (`-norb`).
- `mutopia-fix-1185f/variants-scan.sh`: scans the pieces and the
  variants and compares their contacts with `cdiff.py` and `rows.py`.
- `mutopia-fix-1185f/pnc.sh`: point-and-click in master's
  `build-aux/engrave-piece.sh`; master's build keeps the converted copy
  of each piece in `build/ly` since d70d950f1, and pnc.sh made it do so
  before.
- `mutopia-fix-1185f/midibytes.py`: compares the MIDI files of two
  engravings byte for byte.
- `mutopia-fix-1185f/scan.py`, `collide.py`, `rotscan.py`, `gaps.py`,
  `layout.py`, `compare.py`, `velocities.py`, `warnings.py`: as in
  `mutopia/2026-12-20-review-1185f`.

## Runs

- 50759474964 (5e7e928): the tree of 591e442ca, 62 commits on master
  ced93cfb1, with the build of master at ced93cfb1.  engrave fails at
  its comparison of staff positions with 50652989524, where k581,
  spring, and summer differ on the pages of the changes of this
  revision, and sceaux at its comparison with the published MIDI,
  where Messiah and PremierLivre differ as before; the other jobs pass.
- 50863486207 (709d6fa): the tree of 96fe2660a, 63 commits on master
  3484351eb, with the build of master at 3484351eb, and the new entries
  job, which engraves the three editions of Nicolas Sceaux with the
  build of master and the files of #1183.  The 73 MIDI files of the
  pieces are those of 50759474964 byte for byte, and 139 of the 140 of
  the editions are those of 50652989524; PremierLivre-13.mid differs
  by the after-graces of bar 40.  engrave fails at the same comparison
  as before, and entries at its comparison with the main files of
  50652989524, since 8 Messiah-vocal-keyboard MIDI files exist only
  in the build of master; the other jobs pass.
- 50921538818 (5e37f2b): the same tree under ftp/, that of 0aa92e5fc,
  with the build of master at dc08d79ce, compared with 50863486207.
  Every job passes: the MIDI files, staff positions, gaps, contacts,
  and warnings are the same, but for lines "Fontconfig error: No
  writable cache directories".
