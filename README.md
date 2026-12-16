<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of #1178, the 46 pieces engrave with LilyPond 2.26.0 and the same MIDI, and one-removal variants find the spacing settings that compress pages of 4 of them

Review of the pull request
<https://github.com/MutopiaProject/MutopiaProject/pull/1178>
(`treewide/unfold-repeats`), engraved with LilyPond 2.26.0 and the tooling
of collection-pages at 11009e078 on `ubuntu-latest`.  The workflow
[mutopia-review-1178.yml](.github/workflows/mutopia-review-1178.yml) applies
a patch from [mutopia-review-1178/patches](mutopia-review-1178/patches) or
[mutopia-review-1178/single](mutopia-review-1178/single), the diff of
`ftp/` from master (386c76044) to the files engraved, runs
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

## Run 49802766867: one setting removed per job

Commit 66f39cf.  Each keep-* job engraves a piece as 567a39023 with
14084a171 has it: op149-10 and op149-14 with `ragged-bottom = ##t` and
the rest of their layout code, op149-21 with its `\paper` and `\layout`,
KV495 with the `\paper` block of Score.ly.  Each other job removes one
setting from one piece.  A lilypond wrapper writes the arguments of each
run to the log, which places each warning by paper size.  Compressed
pages are those that LilyPond warns about, and, for the scores that are
not ragged, those whose staff or system gaps, measured with pymupdf, are
below the natural ones (39.8 pt between systems at staff size 20, 19.8 pt
between staves at staff size 16).

| Job | Removed | Compressed pages |
|---|---|---|
| keep-10 | nothing | letter 3 |
| 10-msp | `markup-system-spacing #'padding = #4` | none |
| 10-sgp | StaffGrouper `padding = #8` | A4 3, letter 3 |
| 10-sgd | StaffGrouper `basic-distance = #16` | none |
| 10-ssd | SpacingSpanner `base-shortest-duration` | letter 3 |
| 10-pb | `\pageBreak` of secondoUp | A4 1, letter 2 and 3 |
| keep-14 | nothing | A4 2 and 3, letter 2 and 3 |
| 14-msp | `markup-system-spacing #'padding = #4` | A4 2, letter 2 and 3 |
| 14-sgp | StaffGrouper `padding = #5` | A4 2 and 3, letter 2 and 3 |
| 14-sgd | StaffGrouper `basic-distance = #16` | none |
| 14-ssd | SpacingSpanner `base-shortest-duration` | A4 2 and 3, letter 2 and 3 |
| 14-pb | `\pageBreak` of secondoAllegrettoUp | A4 1 to 3, letter 1 to 3 |
| keep-21 | nothing | A4 3 (over-full by 3.7 staff spaces) |
| 21-msp | `markup-system-spacing #'padding = #4` | none |
| 21-sgp | StaffGrouper `padding = #5` | letter 3 (system gaps 35.5 pt), no warning |
| 21-ott | OttavaBracket `padding = #2` | A4 3 (over-full by 1.2 staff spaces) |
| keep-kv | nothing | A4 3, 9, 12, 13 (13 over-full by 2.8 staff spaces), letter 9 and 12 |
| kv-rlb | `ragged-last-bottom = ##f` | as keep-kv |
| kv-si | `short-indent = 5\mm` | A4 9 and 12, letter 9 and 12, no warning; A4 41 pages in place of 42 |
| kv-size | `set-global-staff-size 16` | A4 29 and 40 of 60, letter 11 of 67, no warning |
| kv-pb1 | first `\pageBreak` of Score.ly | as keep-kv and A4 20, letter 19 |
| kv-pb2 | second `\pageBreak` of Score.ly | as keep-kv |

The MIDI files of every job are byte for byte those of its keep-* job.

## Run 49805988601: the 46 pieces at 6cbe266ba and at the rewritten branch

Commit 46da2df.  after is 6cbe266ba (the files of e16edf1ec), new is
81d8f394f, whose files 58bda5137, the head of the pull request, keeps:
op149-10 without `markup-system-spacing` and the StaffGrouper
`basic-distance`, op149-14 without the StaffGrouper `basic-distance`,
op149-21 without `markup-system-spacing`, KV495 without `short-indent`.

| Files | Engraved | Same MIDI notes as published | Compressed pages of op149-10, op149-14, op149-21, KV495 |
|---|---|---|---|
| after | 46 of 46 | 44 of 46 | op149-10 letter 3, op149-14 A4 2 and 3 and letter 2 and 3, KV495 A4 and letter 9 and 12, none of them warned |
| new | 46 of 46 | 44 of 46 | KV495 A4 and letter 9 and 12, not warned |

Both jobs fail only at the comparison with the published MIDI, for the two
horn concertos.  The convert-ly of the build keeps all 184 added lines of
the 47 changed files.  The 50 MIDI files of new are byte for byte those of
after, the page counts of every PDF are the same, and the only message
that differs is "Fontconfig error: No writable cache directories" in the
log of BrahmsJ/O39/brahms-vals9 of after.
