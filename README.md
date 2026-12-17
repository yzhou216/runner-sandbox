<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: pull request 1180 (treewide/other-2) after its fourth review, engraving, layout variants, and MIDI with LilyPond 2.26

Session for <https://github.com/MutopiaProject/MutopiaProject/pull/1180>,
branched from `mutopia/2026-12-16-review-1180`, whose `mutopia-review-1180`
directory records the earlier runs.  Each job of
`.github/workflows/mutopia-fix-1180.yml` runs on ubuntu-latest
(x86_64-linux) with LilyPond 2.26.0 and the tooling of collection-pages
(MutopiaProject/MutopiaProject#1176) at 00955a7d7.  It engraves the
snapshot of one variant under `mutopia-fix-1180/variants/VARIANT/ftp`,
lists the status and warnings of each piece and the pages of each PDF, and
compares the notes and the bytes of each MIDI file with those of
d394c212e, the head of the pull request before the review (engrave-padding
artifact of run 49804336598).  The variants new and final also compare
the notes with the published MIDI.

`mutopia-fix-1180/gaps` has, for each variant, the output of
`tools/gaps.py` on its PDFs, the gaps between the staves of each system and
between systems in staff spaces, and of `tools/judge.py`, the pages with a
gap below its default value.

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
| final | all 13 | the pull request at 9da50109a: new with the `breaks` of rach-prelude23-05 removed |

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

## Outcome

The pull request was pushed as 9da50109a, with the `breaks` of
rach-prelude23-05 removed after variant rach-d.  No variant removes the
compressed pages of HWV370, Fantasia, Erlkoenig_alt, or Traviata_13; the
pull request lists them.
