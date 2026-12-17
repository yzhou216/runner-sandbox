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
pages are those that LilyPond warns about and those whose staff,
staff-group, or system gaps, measured with pymupdf by
[gaps.py](mutopia-review-1178/gaps.py), are below the natural ones:
24.91, 32.38, and 39.85 pt at staff size 20, 19.93, 25.90, and 31.88 pt
at staff size 16, and 59.78 pt between the staves of op149-10 and
op149-14 with `basic-distance = #16`.  LilyPond warns about a compressed
page only when `ragged-bottom` is set or the page is over-full.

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
| 21-sgp | StaffGrouper `padding = #5` | letter 3 (system gaps 35.46 pt), no warning |
| 21-ott | OttavaBracket `padding = #2` | A4 3 (over-full by 1.2 staff spaces) |
| keep-kv | nothing | A4 3, 9, 12, 13 (13 over-full by 2.8 staff spaces), letter 9 and 12 |
| kv-rlb | `ragged-last-bottom = ##f` | as keep-kv |
| kv-si | `short-indent = 5\mm` | A4 9, 12, 19, and 20, letter 9 and 12, no warning; A4 41 pages in place of 42 |
| kv-size | `set-global-staff-size 16` | A4 29 and 40 of 60, letter 3, 6, 7, 8, 13, 14, 17, 18, 19, 31, 37, 39, 42, and 55 of 67, no warning |
| kv-pb1 | first `\pageBreak` of Score.ly | as keep-kv and A4 19 and 20, letter 19 |
| kv-pb2 | second `\pageBreak` of Score.ly | as keep-kv |

The MIDI files of every job are byte for byte those of its keep-* job.

## Run 49805988601: the 46 pieces at 6cbe266ba and at the rewritten branch

Commit 46da2df.  after is 6cbe266ba (the files of e16edf1ec), new is
81d8f394f, whose files 58bda5137, the earlier head of the pull request, keeps:
op149-10 without `markup-system-spacing` and the StaffGrouper
`basic-distance`, op149-14 without the StaffGrouper `basic-distance`,
op149-21 without `markup-system-spacing`, KV495 without `short-indent`.

| Files | Engraved | Same MIDI notes as published | Compressed pages of op149-10, op149-14, op149-21, KV495 |
|---|---|---|---|
| after | 46 of 46 | 44 of 46 | op149-10 letter 3 and 4, op149-14 A4 2 and 3 and letter 2 to 4, KV495 A4 9, 12, 19, and 20 and letter 9 and 12, none of them warned |
| new | 46 of 46 | 44 of 46 | KV495 A4 9, 12, 19, and 20 and letter 9 and 12, not warned |

Both jobs fail only at the comparison with the published MIDI, for the two
horn concertos.  The convert-ly of the build keeps all 184 added lines of
the 47 changed files.  The 50 MIDI files of new are byte for byte those of
after, the page counts of every PDF are the same, and the only message
that differs is "Fontconfig error: No writable cache directories" in the
log of BrahmsJ/O39/brahms-vals9 of after.

## The head 720f13b6d, without a new run

720f13b6d, the head of the pull request after 58bda5137, removes only the
StaffGrouper `basic-distance` from op149-10 and keeps
`markup-system-spacing`.  Its op149-10.ly is byte for byte the file that
the 10-sgd job of run 49802766867 engraved (blob 7de7debe5), which has
no compressed page and no warning and passes `make check-pieces
check-glyphs`; its other files are those of 81d8f394f.  The two scores
of KV495 of kv-si are byte for byte those of after and new of run
49805988601.

| Score of KV495 at 720f13b6d | Page | Staff gap | Staff-group gap | System gap |
|---|---|---|---|---|
| A4 | 9 | 18.77 | 24.45 | 29.56 |
| A4 | 12 | 18.67 | 24.33 | 29.36 |
| A4 | 19 | 19.80 | 25.75 | 31.64 |
| A4 | 20 | 19.52 | 25.40 | 31.08 |
| letter | 9 | 16.45 | 21.56 | 24.93 |
| letter | 12 | 16.42 | 21.53 | 24.88 |

The PDF files of the parts of KV495 are byte for byte the same in
keep-kv, kv-si, after, and new.  Their compressed pages, at staff size
20, with system gaps of 35.04 to 39.77 pt in place of 39.85 and no
warning: Violin2 A4 1 to 6 and letter 1, Bass A4 1 and letter 4, and
letter Horn 4, HornInF 4, Viola 5, and Violin1 5.
