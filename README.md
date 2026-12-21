<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of pull request 1186 (treewide/convert-ly-gaps) at c1293b0b5, merged with master ced93cfb1 and engraved with LilyPond 2.26.0 and the build of master

Engraving, on `ubuntu-latest` with LilyPond 2.26.0 and the build of
master at ced93cfb1, of the 49 pieces of
<https://github.com/MutopiaProject/MutopiaProject/pull/1186> at
c1293b0b52d27541faaad27cb90d9078afdfda3c merged with master, and of the
same pieces on master alone, for review.  The workflow compares the MIDI
with the files that <https://www.mutopiaproject.org/> publishes, measures
the staff gaps and margins of every PDF, and scans every page for
collisions.

## Runs

All jobs ran on `ubuntu-latest`.

- 50806902780 (`mutopia-review-1186a.yml`, commit 77f80b1): the merge
  tree is 9c90c24c8; master alone fails all 49 pieces; the merge engraves
  all 49 in both runs, and `check-pieces` and `check-glyphs` pass.  The
  build of master takes only `eine-kleine-nachtmusik-mvt1.ly` of KV525
  and only `french-suite-3.ly` of BWV 814, so neither publishes its parts
  or movements.  The MIDI of 23 pieces differs from the published files.
  The scan finds collisions at extra-offset macros in Archangelsky and
  Ippolitov-Ivanov, text through beams in Suleika-2, and an over-long
  system on most pages of the three D733 marches.
- 50866483725 (`mutopia-review-1186a-variants.yml`, commit a94a19f):
  - base: the merge, for comparison.
  - kv525-ily: the 2.10 source of KV525 split into .ily files fails in
    the build's convert-ly copy on `\deprecatedcresc`, as the update
    expects, since the crescendos need hand edits.
  - noapp: without the extra-offset overrides, Archangelsky has no strong
    contacts (18 before) and Ippolitov-Ivanov 10 (75 before).
  - suleika-dynamics: the built-in Dynamics context leaves the 110
    contacts of Suleika-2 as they were.
  - french-ragged: without ragged-bottom, french-suite-3 has 5 and 6
    compressed pages (3 and 3 before).
  - d733-paper: without line-width and left-margin, the same system on
    each page still runs 38 pt past the line width.
- 50918946139 (same workflow, commit 2cd2d7a), kv525-ily26: the 2.26
  source of the merge with each part's music in an .ily file, without
  iftop, istop, and `\bookOutputName`, engraves the score and the four
  parts in both runs with no warnings (16 before), no compressed or
  over-full pages, and no strong contacts, and its MIDI file is the same
  as that of the merge.
