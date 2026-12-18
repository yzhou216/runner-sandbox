<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of #1178, the 46 pieces engrave with LilyPond 2.26.0 and the same MIDI, one-removal variants find the spacing settings that compress pages of 4 of them, 95 pages of 16 pieces stay compressed without a warning, and bar lines strike through 44 texts

Review of the pull request
<https://github.com/MutopiaProject/MutopiaProject/pull/1178>
(`treewide/unfold-repeats`), engraved with LilyPond 2.26.0 and the tooling
of collection-pages at 11009e078 (runs up to 49805988601) and at 00955a7d7
(run 50076196859) on `ubuntu-latest`.  The workflow
[mutopia-review-1178.yml](.github/workflows/mutopia-review-1178.yml) applies
a patch from [mutopia-review-1178/patches](mutopia-review-1178/patches) or
[mutopia-review-1178/single](mutopia-review-1178/single), the diff of
`ftp/` from master (386c76044), or from 37e804ce2, the base of the pull
request, for the `r8-` patches, to the files engraved, runs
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
Measured again with
[gaps-r8.py](mutopia-review-1178/gaps-r8.py) as for run 50076196859,
every job has the same compressed pages.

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

## Run 50076196859: the 46 pieces at 720f13b6d and b6cfc7d9f

Commit 4f8e8cc, with the tooling of collection-pages at 00955a7d7, the head
of #1176 when it ran.  before engraves 720f13b6d
([r8-before.diff](mutopia-review-1178/patches/r8-before.diff)), final the
tree of b6cfc7d9f, the head of the pull request after this run, which adds
the removal of `foot-separation = 2\cm` from op149-23
([r8-final.diff](mutopia-review-1178/patches/r8-final.diff)).  The
tooling writes its metadata as Scheme, which `compare-midi.sh` and the
summary step now read.

| Files | Engraved | Same MIDI notes as published |
|---|---|---|
| before, 720f13b6d | 46 of 46 | 44 of 46 |
| final, b6cfc7d9f | 46 of 46 | 44 of 46 |

Both jobs fail only at the comparison with the published MIDI, for the two
horn concertos; `make check-pieces check-glyphs` passes, and the
convert-ly of the build keeps all 184 added lines.  The 50 MIDI files of
final are byte for byte those of before and of the new job of run
49805988601, and its 136 PDF files those of before: LilyPond 2.26.0
ignores `foot-separation`.  Against run 49805988601, the PDF files of
op149-10 differ, as 720f13b6d changed its file, and page 1 of the 8 pieces
of O163 and of Armide, where the tooling at 00955a7d7 prints the composer
of the catalog above the title; the page counts and the warnings are the
same.  No log has "compressing over-full page".

[gaps-r8.py](mutopia-review-1178/gaps-r8.py) measures the smallest staff,
staff-group, system, and movement gap of every page of every PDF file and
flags a page where one lies more than 0.02 pt below the natural gap, the
`basic-distance` of its spacing, or its `minimum-distance` where larger,
less the 4 staff spaces of a staff, which
[gaps-r8.conf](mutopia-review-1178/gaps-r8.conf) gives for each piece.  A
movement gap lies between the last system of a score and the first system
of the next score with no title between them, which `score-system-spacing`
spaces, as in the parts of KV447 and KV495 and the score of KV447.  The gap
below the last staff of the GrandStaff of the violins in the scores of
KV447 and KV495 is a staff-group gap, which `staffgroup-staff-spacing`
spaces.  Gaps across the title of a score, the piece header of O149 and
O163, are left out.  After the run, the script was corrected to subtract
unrounded positions and to measure these movement and staff-group gaps, and
run again locally on the PDF files of the run.  It flags the same 95 pages
of 16 pieces in final, in before, and in run 49805988601, none of them
below the minimum gaps ([gaps-final.tsv](mutopia-review-1178/results/gaps-final.tsv)).
The version of the run flagged 96: it rounded positions to 0.01 pt before
subtracting, which put the smallest gap of page 2 of the letter part
Bass.pdf of KV495, 39.839 pt against a natural 39.851, more than 0.02 pt
below.  On the 95 pages,
[bridges-r8.py](mutopia-review-1178/bridges-r8.py), run locally, finds ink
that joins two staves, with the bar lines masked out, only in a cross-staff
beam on page 5 of the letter score of beethoven_rondo_op129.  Neither
script finds every over-full page: on the over-full A4 pages of keep-kv
and keep-21 of run 49802766867, bridges-r8.py finds no such ink, and
gaps-r8.py flags the staff and system gaps of keep-kv below the minimum
but those of keep-21 only below the natural gaps.  The warning of
LilyPond shows an over-full page.

[textbars-r8.py](mutopia-review-1178/textbars-r8.py), run locally, finds 44
texts that a bar line or a span bar strikes through, on 33 pages of 10
pieces, the same in final, in before, and in run 49805988601
([textbars-final.tsv](mutopia-review-1178/results/textbars-final.tsv)), and
a rendering of each confirms it.  The keep-14 and keep-kv jobs of run
49802766867 have the same ones in op149-14 and KV495, those of KV495 on A4
pages 30, 31, 37, and 41 of 42.

| Piece | File | Paper | Natural gaps, pt | Compressed pages: smallest gaps, pt |
|---|---|---|---|---|
| BeethovenLv/O129/beethoven_rondo_op129 | beethoven_rondo_op129-a4.pdf | A4 | staff 31.88, system 43.84 | 1: staff 31.88, system 34.66 (of 10) |
| BeethovenLv/O129/beethoven_rondo_op129 | beethoven_rondo_op129-let.pdf | letter | staff 31.88, system 43.84 | 1: staff 31.88, system 43.49; 2: staff 31.88, system 42.08; 3: staff 31.88, system 41.04; 4: staff 31.88, system 42.39; 5: staff 31.88, system 41.59; 6: staff 31.88, system 41.33; 7: staff 31.88, system 40.47; 8: staff 31.88, system 42.08; 9: staff 31.88, system 41.31; 10: staff 31.88, system 41.31 (of 10) |
| DiabelliA/O149/diabeli.op149.1 | diabeli.op149.1-a4.pdf | A4 | staff 79.70, system 89.66 | 1: staff 50.55, system 76.21; 2: staff 50.55, system 76.21 (of 2) |
| DiabelliA/O149/diabeli.op149.1 | diabeli.op149.1-let.pdf | letter | staff 79.70, system 89.66 | 1: staff 43.01, system 72.73; 2: staff 43.01, system 72.73 (of 2) |
| DiabelliA/O149/diabeli.op149.2 | diabeli.op149.2-a4.pdf | A4 | staff 79.70, system 89.66 | 1: staff 49.24, system 75.60; 2: staff 49.24, system 75.60 (of 2) |
| DiabelliA/O149/diabeli.op149.2 | diabeli.op149.2-let.pdf | letter | staff 79.70, system 89.66 | 1: staff 72.83, system 86.49; 2: staff 72.83, system 86.49 (of 2) |
| DiabelliA/O149/op149-16 | op149-16-a4.pdf | A4 | staff 24.91, system 39.85 | 2: staff 33.49, system 30.66; 3: staff 33.55, system 33.34 (of 3) |
| DiabelliA/O149/op149-17 | op149-17-let.pdf | letter | staff 24.91, system 39.85 | 2: staff 54.63, system 37.59 (of 3) |
| DiabelliA/O149/op149-20 | op149-20-a4.pdf | A4 | staff 59.78, system 39.85 | 1: staff 49.67, system 35.36; 2: staff 49.67 (of 2) |
| DiabelliA/O149/op149-20 | op149-20-let.pdf | letter | staff 59.78, system 39.85 | 1: staff 38.91, system 30.58; 2: staff 41.43 (of 2) |
| DiabelliA/O149/op149-22 | op149-22-let.pdf | letter | staff 24.91, system 39.85 | 1: staff 33.87, system 38.17 (of 2) |
| DiabelliA/O149/op149-23 | op149-23-a4.pdf | A4 | staff 49.81, system 39.85 | 1: staff 39.91, system 34.19; 2: staff 40.85, system 34.19 (of 2) |
| DiabelliA/O149/op149-23 | op149-23-let.pdf | letter | staff 49.81, system 39.85 | 1: staff 49.34, system 39.58; 2: staff 46.41, system 37.91 (of 2) |
| DiabelliA/O149/op149-25 | op149-25-let.pdf | letter | staff 24.91, system 39.85 | 1: staff 40.85, system 32.76; 2: staff 40.85, system 32.76 (of 2) |
| DiabelliA/O149/op149-3 | op149-3-a4.pdf | A4 | staff 79.70, system 89.66 | 1: staff 50.74, system 76.30; 2: staff 41.25, system 71.92; 3: staff 41.25, system 71.92 (of 3) |
| DiabelliA/O149/op149-3 | op149-3-let.pdf | letter | staff 79.70, system 89.66 | 1: staff 40.93, system 71.77; 2: staff 32.34, system 67.80; 3: staff 39.22, system 67.80 (of 3) |
| DiabelliA/O149/op149-4 | op149-4-a4.pdf | A4 | staff 69.74, system 89.66 | 1: staff 52.13, system 80.06; 2: staff 33.63, system 69.97 (of 2) |
| DiabelliA/O149/op149-4 | op149-4-let.pdf | letter | staff 69.74, system 89.66 | 2: staff 47.54, system 77.55 (of 2) |
| DiabelliA/O149/op149-7 | op149-7-a4.pdf | A4 | staff 24.91, system 39.85 | 2: staff 40.85, system 38.07 (of 4) |
| DiabelliA/O149/op149-7 | op149-7-let.pdf | letter | staff 24.91, system 39.85 | 1: staff 37.48, system 33.95; 2: staff 40.85, system 30.94 (of 4) |
| DiabelliA/O163/diabeli.op163.s1-1 | diabeli.op163.s1-1-a4.pdf | A4 | staff 24.91, system 39.85 | 2: staff 18.89, system 28.55; 3: staff 25.27, system 28.79 (of 3) |
| DiabelliA/O163/diabeli.op163.s1-2 | diabeli.op163.s1-2-let.pdf | letter | staff 24.91, system 39.85 | 3: staff 25.41, system 31.96; 4: staff 36.05, system 31.96 (of 4) |
| MozartWA/KV447/MozartHornConcerto3 | clarinet2.pdf | A4 | system 39.85, movement 49.81 | 1: system 39.82 (of 3) |
| MozartWA/KV447/MozartHornConcerto3 | horn.pdf | A4 | system 39.85, movement 49.81 | 1: system 38.78; 3: system 38.10, movement 47.18 (of 4) |
| MozartWA/KV447/MozartHornConcerto3 | horn_f.pdf | A4 | system 39.85, movement 49.81 | 1: system 33.92; 2: system 37.32, movement 46.02 (of 4) |
| MozartWA/KV447/MozartHornConcerto3 | score.pdf | A4 | staff 19.93, staff group 25.90, system 31.88, movement 39.85 | 9: staff 19.53, staff group 25.41, system 31.09 (of 37) |
| MozartWA/KV447/MozartHornConcerto3 | viola.pdf | A4 | system 39.85, movement 49.81 | 1: system 35.84; 2: system 34.92; 3: system 38.51, movement 47.80; 4: system 38.72, movement 48.12; 5: system 39.79; 6: system 36.86 (of 6) |
| MozartWA/KV447/MozartHornConcerto3 | violin1.pdf | A4 | system 39.85, movement 49.81 | 3: system 38.46, movement 47.73 (of 7) |
| MozartWA/KV447/MozartHornConcerto3 | violin2.pdf | A4 | system 39.85, movement 49.81 | 3: system 38.69 (of 7) |
| MozartWA/KV447/MozartHornConcerto3 | horn.pdf | letter | system 39.85, movement 49.81 | 1: system 36.18; 2: system 38.86, movement 48.33; 3: system 38.09, movement 47.17 (of 4) |
| MozartWA/KV447/MozartHornConcerto3 | horn_f.pdf | letter | system 39.85, movement 49.81 | 1: system 33.95; 2: system 34.32, movement 41.52; 3: system 38.88, movement 48.37 (of 4) |
| MozartWA/KV447/MozartHornConcerto3 | score.pdf | letter | staff 19.93, staff group 25.90, system 31.88, movement 39.85 | 4: staff 17.39, staff group 22.74, system 26.82; 7: staff 18.66, staff group 24.32, system 29.35; 9: staff 16.57, staff group 21.71, system 25.17 (of 36) |
| MozartWA/KV447/MozartHornConcerto3 | violin1.pdf | letter | system 39.85, movement 49.81 | 1: system 37.04; 3: system 39.20, movement 48.84 (of 7) |
| MozartWA/KV447/MozartHornConcerto3 | violin2.pdf | letter | system 39.85, movement 49.81 | 1: system 36.05; 3: system 38.40, movement 47.64 (of 7) |
| MozartWA/KV495/MozartHornConcerto4 | Bass.pdf | A4 | system 39.85, movement 49.81 | 1: system 39.70 (of 6) |
| MozartWA/KV495/MozartHornConcerto4 | Score.pdf | A4 | staff 19.93, staff group 25.90, system 31.88 | 9: staff 18.77, staff group 24.45, system 29.56; 12: staff 18.67, staff group 24.33, system 29.36; 19: staff 19.80, staff group 25.75, system 31.64; 20: staff 19.52, staff group 25.40, system 31.08 (of 41) |
| MozartWA/KV495/MozartHornConcerto4 | Violin2.pdf | A4 | system 39.85, movement 49.81 | 1: system 39.35; 2: system 35.47; 3: system 35.04; 4: system 38.44, movement 47.70; 5: system 38.18, movement 47.30; 6: system 38.66 (of 7) |
| MozartWA/KV495/MozartHornConcerto4 | Bass.pdf | letter | system 39.85, movement 49.81 | 4: system 38.84, movement 48.30 (of 6) |
| MozartWA/KV495/MozartHornConcerto4 | Horn.pdf | letter | system 39.85, movement 49.81 | 4: system 39.47, movement 49.25 (of 6) |
| MozartWA/KV495/MozartHornConcerto4 | HornInF.pdf | letter | system 39.85, movement 49.81 | 4: system 39.47, movement 49.25 (of 6) |
| MozartWA/KV495/MozartHornConcerto4 | Score.pdf | letter | staff 19.93, staff group 25.90, system 31.88 | 9: staff 16.45, staff group 21.56, system 24.93; 12: staff 16.43, staff group 21.53, system 24.88 (of 41) |
| MozartWA/KV495/MozartHornConcerto4 | Viola.pdf | letter | system 39.85, movement 49.81 | 5: system 38.90, movement 48.38 (of 7) |
| MozartWA/KV495/MozartHornConcerto4 | Violin1.pdf | letter | system 39.85, movement 49.81 | 5: system 39.53, movement 49.34 (of 8) |
| MozartWA/KV495/MozartHornConcerto4 | Violin2.pdf | letter | system 39.85, movement 49.81 | 1: system 39.77 (of 8) |
