<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: pull request 1180 (treewide/other-2) after its reviews, engraving, layout variants, MIDI, and collisions with LilyPond 2.26

Session for <https://github.com/MutopiaProject/MutopiaProject/pull/1180>,
branched from `mutopia/2026-12-16-review-1180`, whose `mutopia-review-1180`
directory records the earlier runs.  Each job of
`.github/workflows/mutopia-fix-1180.yml` runs on ubuntu-latest
(x86_64-linux) with LilyPond 2.26.0 and the tooling of collection-pages
(MutopiaProject/MutopiaProject#1176), at 00955a7d7 for runs 50076881715
and 50130958868 and at 034e8f0a4 for run 50227658092.  It engraves the
snapshot of one variant under `mutopia-fix-1180/variants/VARIANT/ftp`,
lists the status and warnings of each piece and the pages of each PDF, and
compares the notes and the bytes of each MIDI file with those of the head
before the review: d394c212e (engrave-padding artifact of run
49804336598) for the first two runs, and 9da50109a (engrave-final
artifact of run 50130958868) for run 50227658092.  The variants new and
final also compare the notes with the published MIDI.

`mutopia-fix-1180/gaps` has, for each variant, the output of
`tools/gaps.py` on its PDFs, the gaps between the staves of each system and
between systems in staff spaces, and of `tools/judge.py`, the pages with a
gap more than 0.05 staff spaces below its default value.  For run
50227658092, `gaps/final.overlap.txt` is the output of `tools/overlap.py`
on the PDFs of final: the glyphs of one staff whose outline boxes overlap
those of the next staff, and the area of ink that each pair has in
common.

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
