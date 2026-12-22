<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of pull request 1190 (treewide/auto-beam) at e25b16750, engraved with LilyPond 2.26.0 and the build of the head, with beams compared to the published editions

Engraving, on `ubuntu-latest` with LilyPond 2.26.0 and the build of the
head, of the 70 pieces of
<https://github.com/MutopiaProject/MutopiaProject/pull/1190> at
e25b167503161fa9ec785b6ddbdd05ec0dd66d6c, and of the same pieces on
master 773735808, for review.  The workflow dumps the beam groups of
every bar and compares them with the old engravings of run 49395557877,
compares the MIDI with the translated build of run 49483542209 and with
the files that <https://www.mutopiaproject.org/> publishes, measures the
staff gaps and margins of every PDF, and scans every page for
collisions.

## Runs

All jobs ran on `ubuntu-latest`.

- 50973035750 (`mutopia-review-1190a.yml`, commit 26fb615):
  - master alone fails all 70 pieces (`check-pieces` 2).
  - The head engraves all 70 in both runs, in three groups, and
    `check-pieces` and `check-glyphs` pass.
  - The MIDI of the head is the same as that of the translated build
    for 160 of 160 files, so deleting the auto-beam settings changes no
    note.  Against the 134 published MIDI files, 130 pair, 64 have the
    same notes and 66 differ; the right hand of O17 movement 3 is 193/192
    of a quarter late after a grace group at PianoMvtII.ily:31.
  - The beaming of 47 pieces differs from the old engravings in bars
    that the deleted settings grouped; the published PDFs show the old
    grouping.
  - The head logs 2318 warning lines; the description's table misses
    the compressed pages of SchubertAufDemStrom (letter).
  - The scan finds beams through noteheads at the Beam.positions
    overrides of bwv544, chp-10-01 and moonlight3, ties through beams at
    the `\moveTie` macros of moonlight3, a slur through a beam at the
    `BogenKurve` macro of Chop-28-4a, and a fingering in a beam at the
    TextScript extra-offset of chp-10-01.
  - Over-full pages: the A4 score of NineGermanArias runs its staves
    17 pt past the right edge on page 3 (`system-count = #10` of
    hwv202.ily), a beam of chp-10-01 leaves the top of letter page 5, the
    "sempre cresc" of Horn3 leaves the right edge of page 2, and the
    instrument names of the Sonataduodecima score start 2.4 pt from the
    left edge.
