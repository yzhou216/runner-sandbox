<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: pull request 1180 (treewide/other-2) after its reviews, engraving, layout and collision variants, MIDI, and collision scans with LilyPond 2.26

Session for <https://github.com/MutopiaProject/MutopiaProject/pull/1180>,
branched from `mutopia/2026-12-16-review-1180`, whose `mutopia-review-1180`
directory records the earlier runs.  Each job of
`.github/workflows/mutopia-fix-1180.yml` runs on ubuntu-latest
(x86_64-linux) with LilyPond 2.26.0 and the tooling of collection-pages
(MutopiaProject/MutopiaProject#1176), at 00955a7d7 for runs 50076881715
and 50130958868, at 034e8f0a4 for run 50227658092, at 941f9ab09 for run
50451027411, and at c53184fe2 for run 50455104172.  It engraves the
snapshot of one variant under `mutopia-fix-1180/variants/VARIANT/ftp`,
lists the status and warnings of each piece and the pages of each PDF, and
compares the notes and the bytes of each MIDI file with those of the head
before the review: d394c212e (engrave-padding artifact of run
49804336598) for the first two runs, 9da50109a (engrave-final artifact
of run 50130958868) for run 50227658092, and cd3b76af4 (engrave-final
artifact of run 50227658092) for the later runs.  The variants new and
final also compare the notes with the published MIDI.

`mutopia-fix-1180/gaps` has, for each variant, the output of
`tools/gaps.py` on its PDFs, the gaps between the staves of each system and
between systems in staff spaces, and of `tools/judge.py`, the pages with a
gap more than 0.05 staff spaces below its default value.  For run
50227658092, `gaps/final.overlap.txt` is the output of `tools/overlap.py`
on the PDFs of final: the glyphs of one staff whose outline boxes overlap
those of the next staff, and the area of ink that each pair has in
common.  `gaps/final.txt` and `gaps/final.judge.txt` are now those of
run 50451027411.

`mutopia-fix-1180/collisions` has the collision scans of the later runs.
`tools/scan.py` draws each class of object of a PDF on a raster of its
own, 6 pixels per point, and lists where two classes that should not
touch share at least 0.15 square points of ink, and where two glyphs of
different text runs do; `collisions/final` has its output for the PDFs of
final of run 50451027411, which are the same files as those of run
50455104172.  `tools/sites.py` groups the hits of local builds of the same
files with point-and-click links into sites, with the bars from a log of
the bar of each grob (`tools/barlog.ily`, included with
`-dinclude-settings`) and the appearance code at each linked line;
`collisions/sites.txt` is its output.  `tools/vcmp.py` compares the scan
of a variant with that of cd3b76af4; `collisions/variants` has its output
for each variant of run 50451027411, "gone" for collisions of cd3b76af4
that the variant lacks and "new" for those it adds.  `tools/variants.py`
makes these variants, `tools/sheet.py` and `tools/anchor.py` crop sites
from the new and the published PDFs for viewing.  These tools need
Python with pymupdf, numpy, scipy, fontTools, and Pillow.

## Variants

| Variant | Pieces | Change against `new` |
|---|---|---|
| new | all 13 | none: the pull request rebuilt at 99d9d12af |
| hwv-b1 | hwv370 | remove the 8 `\break` of HWV370-piano-1.ly |
| hwv-b2 | hwv370 | remove the `\break` of HWV370-piano-2.ly |
| hwv-b4 | hwv370 | remove the 3 `\pageBreak` of HWV370-piano-4.ly |
| hwv-v4 | hwv370 | remove the `\noPageBreak` of HWV370-violin-4.ly |
| hwv-pb-p2, hwv-pb-p3, hwv-pb-p4, hwv-pb-v3 | hwv370 | put back one of the four page breaks at the start of a movement |
| fan-e1, fan-e2 | Fantasia | remove the first or the second `\break` of Fantasia.ly |
| rach-d | rach-prelude23-05 | remove the use of `breaks` |
| rach-e | rach-prelude23-05 | remove the `\break` and `\noBreak` of the dynamics |
| rach-f | rach-prelude23-05 | remove the four spacing settings of the paper block |
| rach-g | rach-prelude23-05 | remove `ragged-last`, `ragged-bottom`, and `ragged-last-bottom` |
| rach-h | rach-prelude23-05 | remove the StaffGrouper `basic-distance` override |
| erl-a | Erlkoenig_alt | remove `between-system-padding` as convert-ly writes it |
| erl-b | Erlkoenig_alt | remove the `\pageBreak` before the last three bars |
| erl-c | Erlkoenig_alt | remove `ragged-last-bottom = ##f` |
| trav-a, trav-b, trav-c, trav-d | Traviata_13 | remove the `\pageBreak`s, the `\break`s, the `\noBreak`s, or `ragged-last-bottom = ##f` |
| final | all 13 | run 50130958868: the pull request at 9da50109a, new with the `breaks` of rach-prelude23-05 removed; run 50227658092: the pull request at f3ec644c3 |

Variants of run 50227658092, against `final` at f3ec644c3:

| Variant | Pieces | Change against `final` |
|---|---|---|
| tj-sub | pictures-at-an-exhibition | two-jews.ly with its beam subdivision code as convert-ly writes it |
| titel-hs, titel-fs, titel-hf | Titelouze-Conditor_alme_siderum-1er_verset | put back `head-separation`, `foot-separation`, or both |
| veni-y1, veni-y2, veni-y12 | Veni_Creator-1er_verset | put back the first, the second, or both `minimum-Y-extent` overrides |
| hwv-mve | hwv370 | remove `minimumVerticalExtent` from the Dynamics context of pianoLayout |

Variants of run 50451027411, against cd3b76af4, each removing one piece
of appearance code at a collision; `final` is the pull request at
d59b04b4c:

| Variant | Pieces | Change against cd3b76af4 | Result |
|---|---|---|---|
| hor-f1, hor-f2 | horetzky56 | remove the DynamicText extra-offset before the f of bar 1 or of bar 19 | removes the f on the bar line and staff line, or on the staff line; in 9f3d9e0b1 |
| pict-sf | pictures-at-an-exhibition | remove `adjustSf`, sf cresc. sf of bar 15 of No. 9 | removes the sf on the bar line; in 14b63607e |
| pict-sf2 | pictures-at-an-exhibition | remove `adjustSfTwo`, sf of bar 21 of No. 9 | cresc. further into the sf; kept |
| pict-texty | pictures-at-an-exhibition | remove `adjustTextY`, bar 17 of Catacombae | the text still on the bar line; kept |
| pict-slur2 | pictures-at-an-exhibition | remove `slurAdjustTwo`, bar 15 of Catacombae | removes the slur on the dot; in 83bfd20a1 |
| pict-tie | pictures-at-an-exhibition | remove `tieAdjust`, bars 22, 23, 26, 28 of The Great Gate of Kiev | removes the ties on note heads; in abb869279 |
| pict-octtie | pictures-at-an-exhibition | remove `adjustOctaveTie` | adds two note heads on ties; kept |
| pict-slur-brio, pict-slur-molto | pictures-at-an-exhibition | remove `adjustSlur` of baba-allegro-brio.ily or baba-allegro-molto.ily | the flat still on the slur; kept |
| pict-shift | pictures-at-an-exhibition | remove the `\forceShiftOn` of bar 8 of Limoges | no change; kept |
| rach-dim | rach-prelude23-05 | remove `\dyn #'(8 . 6.8)`, dim. of bar 5 | removes the dim. on a staff line; in c9fc9a2cf |
| rach-s607 | rach-prelude23-05 | remove the `\shape` of the slur of bar 41 | removes the slur across the sharp; in 64bbacf65 |
| rach-mdy | rach-prelude23-05 | remove the TextScript extra-offset, m.d. of bar 45 | removes the m.d. on the staff line and flat; in a6e1b198f |
| rach-pppx | rach-prelude23-05 | remove the X-offset of the ppp of bar 50 | removes the ppp on the bar line; in 8fa8ea381 |
| rach-mdx | rach-prelude23-05 | remove the X-offset of the m.d. of bar 45 | the m.d. on a tenuto; kept |
| rach-pppd | rach-prelude23-05 | remove `\dyn #'(4.5 . -5)`, ppp of bar 50 | the ppp further on the bar line; kept |
| rach-ff | rach-prelude23-05 | remove the X-offset of the ff of bar 25 | the ff on the bar line and an accent, letter page 3 compressed with a warning; kept |
| rach-ffy, rach-ffd | rach-prelude23-05 | remove the Y-offset or `\dyn #'(0.3 . 0)` of the ff of bar 70 | the collisions move with the system, or no change; kept |
| rach-acc | rach-prelude23-05 | remove the Script `staff-padding` of the accent of bar 70 | the accent on a rest; kept |
| rach-s476, rach-s619, rach-s621 | rach-prelude23-05 | remove the `\shape` of the slur of bar 49, 45, or 46 | no change, no change, or another natural on a slur; kept |
| erl-tn | Erlkoenig_alt | remove `nombreNoletH`, bars 2 and 4 | removes the 3 on the beam, the 3 touches the staff line; in 93cd58012 |
| erl-mf, erl-p | Erlkoenig_alt | remove the `dynamD` of the mf of bar 45 or the p of bar 115 | removes the dynamic on the slur; in b95c259f3 |
| trav-text, trav-fing | Traviata_13 | remove the TextScript or the Fingering extra-offset of bar 21 | removes the pp on the bar line, or the fingerings on the note heads; in 7649eae37 |

## Runs

- 50076881715: all 23 jobs succeeded.  Every MIDI file has the same notes
  as at d394c212e.
  - new: 12 of 13 engraved, only HaydnFJ/O76/op76-n1 fails,
    check-glyphs passes.  Compressed pages: HWV370-score A4 page 6,
    HWV370-violin A4 pages 1, 3, 4 and letter pages 1, 2, 4, 5,
    Fantasia A4 pages 9, 11, 12, rach-prelude23-05 letter page 3,
    Erlkoenig_alt A4 page 1 and letter pages 4, 5, Traviata_13 letter
    page 9.
  - hwv-pb-p2, hwv-pb-p3, hwv-pb-p4, hwv-pb-v3: each aborts on
    "page-breaking.cc:1125: ... Assertion `my_index == 0' failed".
  - rach-d: no compressed page, 6 pages for A4 and 7 for letter.  rach-f:
    none either, with 6.97 staff spaces against 7 on letter page 3.
    rach-e and rach-g keep letter page 3, and rach-h adds compressed
    pages.
  - Every other variant keeps the compressed pages of its piece or adds
    some.  The lilypond wrapper did not label the warnings, since make
    check-pieces ran without it and engraved the pieces again.
- 50130958868, variant final: 12 of 13 engraved, only op76-n1 fails,
  check-glyphs passes.  The 43 MIDI files have the same notes as at
  d394c212e, and 42 are byte for byte identical; horetzky56.mid has a
  marker with U+1D110 for its `\mark \markup \fermata`.  Against the
  published MIDI, 8 of the 12 pieces are the same.  Compressed pages:
  those of new without rach-prelude23-05.
- 50227658092, tooling 034e8f0a4: all 9 jobs succeeded.
  - final (f3ec644c3): 12 of 13 engraved, only op76-n1 fails,
    check-glyphs passes.  The 43 MIDI files are byte for byte the same as
    at 9da50109a, and the warnings are the same.  Of the other files,
    only the PDFs of pictures-at-an-exhibition, rach-prelude23-05, and
    Traviata_13, the preview of pictures-at-an-exhibition, and the
    sources differ.  Compressed pages: HWV370-score A4 page 6,
    HWV370-violin A4 pages 1, 3, 4 and letter pages 1, 2, 4, 5,
    Fantasia A4 pages 9, 11, 12, rach-prelude23-05 letter page 3,
    Erlkoenig_alt A4 page 1 and letter pages 4, 5, Traviata_13 letter
    page 9.  overlap.py finds 59 pairs of glyphs of adjacent staves
    whose boxes overlap, none of them with ink in common.
  - tj-sub: LilyPond 2.26.0 breaks the inner beam of the groups of four
    sixteenths at the end of bars 2 and 4 and of four thirty-seconds in
    bars 17 and 18 of No. 6 in the middle; final beams them without a
    break, as the published score does.  tj-sub also breaks the
    sixteenth beam at the eighth in the group of a sixteenth triplet, a
    dotted sixteenth, and a thirty-second in bar 1 and in the groups of
    a dotted sixteenth, a thirty-second, and a sixteenth triplet in bars
    17 to 25, as the published score and 9da50109a do; final beams these
    groups without the break.  Same MIDI.
  - titel-hs, titel-fs, titel-hf, veni-y1, veni-y2, veni-y12, hwv-mve:
    the PDF, MIDI, and preview files are byte for byte the same as those
    of final.  titel-hs and titel-hf add the convert-ly message "Not
    smart enough to convert head-separation".  The snapshot of veni-y12
    had a stray copy of the file of final, Veni_Creator-1er_verset.ly.orig,
    which the build put only into the source archive; it is removed from
    the branch.

- 50451027411, tooling 941f9ab09: all 30 jobs succeeded.
  - final (d59b04b4c): 12 of 13 engraved, only op76-n1 fails,
    check-glyphs passes.  The 43 MIDI files are byte for byte the same as
    at cd3b76af4, and the warnings are the same.  Compressed pages: as in
    run 50227658092.  The collision scan of its PDFs is in
    `collisions/final`, its sites in `collisions/sites.txt`.
  - Each of the 29 variants has the same MIDI files as cd3b76af4, and its
    PDFs have the glyph positions of the local build that
    `collisions/variants` compares.  Only rach-ff adds a warning:
    "compressing over-full page by 0.3 staff-spaces" and "page 3 has
    been compressed" for the letter score.
- 50455104172, tooling c53184fe2, variant final only: succeeded.  12 of 13
  engraved, only op76-n1 fails, check-glyphs passes.  Its PDF, MIDI,
  preview, and archive files are byte for byte the same as those of
  final of run 50451027411; only logs and engraving times in the
  metadata differ.  The 43 MIDI files are byte for byte the same as at
  cd3b76af4, and against the published MIDI, 8 of the 12 pieces are the
  same.

## Outcome

The pull request was pushed as 9da50109a, with the `breaks` of
rach-prelude23-05 removed after variant rach-d.  No variant removes the
compressed pages of HWV370, Fantasia, Erlkoenig_alt, or Traviata_13; the
pull request lists them.

After the next review, the pull request was pushed as f3ec644c3: the
`breaks` of rach-prelude23-05 are back, since its letter page 3 is
compressed without a warning and without overlapping ink, and the beam
subdivision code of two-jews.ly is removed after variant tj-sub.
Then only the message of the commit that removes it changed, to name
the beam breaks of bars 1 and 17 to 25 that it loses, and the pull
request was pushed as cd3b76af4, with the same tree as f3ec644c3.

After the fifth review, the pull request was pushed as d59b04b4c, with
11 commits that remove the appearance code that variants of run
50451027411 show to cause collisions, each before the update commit of
its piece: 9f3d9e0b1 (hor-f1, hor-f2), 14b63607e (pict-sf), 83bfd20a1
(pict-slur2), abb869279 (pict-tie), c9fc9a2cf (rach-dim), 64bbacf65
(rach-s607), a6e1b198f (rach-mdy), 8fa8ea381 (rach-pppx), 93cd58012
(erl-tn), b95c259f3 (erl-mf, erl-p), and 7649eae37 (trav-text,
trav-fing).  The code of the other variants stays.
