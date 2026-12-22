<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1189 (35 pieces with Guile errors to LilyPond 2.26): review engravings with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1189> at
its head, 4416236bd, against its base, treewide/sceaux-2.26 (33c640556).
All jobs ran on `ubuntu-latest` (amd64) with Nix and the flake of the
tree, which provides LilyPond 2.26.0 as CI uses.

## Runs

- 50972652363, workflow `mutopia-review-1189a.yml`, commit 967193a:
  - engrave the 35 pieces at the head with the head's build
    (`make pieces`, both paper sizes), in three groups, plain and with
    point-and-click; and at the base, all pieces, plain
  - compare the MIDI of the head with the MIDI the old Mutopia site
    publishes (`compare.py`, `midi-notes.py`)
  - measure staff gaps (`gaps.py`), ink outside the page
    (`overfull.py`), and page sizes
  - scan every page of the point-and-click PDFs for touching ink
    (`scan.py`, `collide.py`), in eight shards
- 51040139287, workflow `mutopia-review-1189a-variants.yml`, commit
  aab8493 (`variant.sh`):
  - staffsize: bwv0036b at the head with
    `#(set-global-staff-size layoutStaffSize)` restored after each
    `layoutStaffSize` definition
  - head: Rameau, Porpora, Clementi, and lwv71 at the head in the C
    locale, as the Nix sandbox of CI runs
  - pre-fix: lwv71 at 8a7aff6cc, before 4416236bd, in the C locale
- 51040139102 was started by the same push as 51040139287 and cancelled;
  it repeated 50972652363.

## Outcome

- Base (33c640556): all 35 pieces fail to engrave (check-pieces 2).
- Head (4416236bd), runner locale C.UTF-8: all 35 pieces engrave on
  both paper sizes (check-pieces 0, check-glyphs 0).
- Head in the C locale: lesFetesDeRamire, Semiramide_riconosciuta, and
  clementi-op42 fail with "In procedure make-regexp: Invalid preceding
  regular expression"; lwv71 engraves.  lwv71 at 8a7aff6cc fails with
  the same error, as in CI.
- staffsize: bwv0036b_vocal has 31 pages at 13.4 and 13.5 pt staves and
  no compressed page, against 53 pages at 19.9 pt and 23 compressed
  pages at the head.  No PDF of the piece has ink outside the page,
  against the titles of the eight entry files and a continuo system
  1038 pt wide at the head.
- MIDI against the old Mutopia site: 14 pieces have the same notes.  The
  others differ by:
  - same-pitch notes that the old LilyPond merged
  - grace note timing
  - articulate.ly ornaments (clementi-op42)
  - eighth notes that convert-ly turns into quarter notes in
    clementi-op42 lessons 13 and 35
  - a correction on master (lesson 32 trio)
  - the missing ALdanceurs score of lwv43
  - renamed files (bwv542, bwv769)
  - drums that the published TenthRegDrums.mid lacks
- Collision scan: about 235,000 rows of touching ink, most of them
  normal contact.  Collisions from the pieces' own code include:
  - the hand-placed tempo text and the moved trill spanners of the
    Reger sonate
  - the marks of bwv0036b, which LilyPond 2.26 engraves on every staff
    that has a Mark_engraver
