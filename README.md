<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of #1178, the 46 pieces engrave with LilyPond 2.26.0 and the same MIDI after removing the layout code that 12 of them warn about

Review of the pull request
<https://github.com/MutopiaProject/MutopiaProject/pull/1178>
(`treewide/unfold-repeats`), engraved with LilyPond 2.26.0 and the tooling
of collection-pages at 11009e078 on `ubuntu-latest`.  The workflow
[mutopia-review-1178.yml](.github/workflows/mutopia-review-1178.yml) applies
a patch from [mutopia-review-1178/patches](mutopia-review-1178/patches), the
diff of `ftp/` from master (386c76044) to the files engraved, runs
`make check-pieces check-glyphs`, and compares the notes of the MIDI files
with those that mutopiaproject.org publishes (`compare-midi.sh` and
`midi-notes.py` from `mutopia/2026-12-14-unfold-repeats`).

## Run 49701402729: layout variants

The 13 pieces whose layout LilyPond warns about at b6aac8e64, the head of
the pull request, with parts of their layout code removed:

| Variant | Removed | Warnings left |
|---|---|---|
| head | nothing | compressed pages in op149-10, op149-14, op149-21, KV495; forced-distance in O163; programming error in op129 |
| rb | `ragged-bottom` of op149-10 and op149-14, `forced-distance` of O163 | none of those |
| p21 | `\paper` and `\layout` spacing of op149-21 | none |
| kv-paper | `\paper` block of Score.ly of KV495 | none |
| kv-size, kv-break | kv-paper and the staff size, or the page breaks | none |
| op129-paper, -beam, -hide, -all | `\paper`, staff size, overrides, `Beam.positions`, `\RemoveEmptyStaves` | the programming error, 4 times |

The MIDI files of every variant are byte for byte those of head, and the
PDF files of O163 without `forced-distance` too.

## Run 49705172139: the 46 pieces

| Files | Engraved | Same MIDI notes as published |
|---|---|---|
| master | 0 of 46 | no MIDI |
| head, b6aac8e64 | 46 of 46 | 44 of 46 |
| after, e16edf1ec (b6aac8e64 with rb, p21, and kv-paper) | 46 of 46 | 44 of 46 |

The jobs fail at the comparison with the published MIDI because of the two
horn concertos, which #1178 explains; master also fails at engraving.  The
MIDI files of after are byte for byte those of head, and only the two
Score.pdf of KV495 differ among its PDF files (A4 41 pages in place of 42).
