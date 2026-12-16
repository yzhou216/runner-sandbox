<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review and cleanup of pull request 1181 (treewide/syntax), layout warnings and MIDI with LilyPond 2.26

Engraving of the pieces of
<https://github.com/MutopiaProject/MutopiaProject/pull/1181> with LilyPond
2.26.0 and the tooling of collection-pages at
11009e0787684f396473d658295f580027c7cdf4, on `ubuntu-latest`, for its
review.  The workflow is `.github/workflows/mutopia-review-1181.yml`.  Each
directory `mutopia-review-1181/variants/NAME` holds the piece directories of
one job; `mutopia-review-1181/variants.py` built the layout variants of the
first run and `mutopia-review-1181/cleanup-edits.py` the cleanup commits and
the tuplet variants.  The notes of each MIDI file are compared with those of
cea390b27, the evidence-after artifact of
<https://github.com/yzhou216/runner-sandbox/actions/runs/49487172474>, and,
from run 49711057874 on, each MIDI file is compared byte for byte with that
of e11df9776, the engrave-head artifact of run 49706933486
(`mutopia-review-1181/compare-bytes.sh`).

## Runs

<https://github.com/yzhou216/runner-sandbox/actions/runs/49705189163>,
success: the five pieces with layout warnings at cea390b27, with one change
of appearance code per job.  Warnings per job, with both paper sizes:

| Job | Piece | Change | Warnings |
|---|---|---|---|
| head | all five | none | 22, 10, 4, 152, 34 |
| m23-a | Mendelssohn-BartholdyF_op_23_No_1 | no `\paper` page count | 10, all `SemiChoirStaff` |
| m23-b | Mendelssohn-BartholdyF_op_23_No_1 | as m23-a, no page breaks | 10, all `SemiChoirStaff` |
| nunc-a | Nunc-dimittis | no `\paper` page and system counts | 0 |
| nunc-b | Nunc-dimittis | as nunc-a, no breaks | 0 |
| w09-a | chopin-op-10-09-wfi | no staff size 19 | 2, page 2 compressed |
| w09-b | chopin-op-10-09-wfi | no `outside-staff-priority` overrides | 4, pages 2 and 3 compressed, as head |
| w09-c | chopin-op-10-09-wfi | no overrides, no staff size | 2, as w09-a |
| ps-a | PS-chopin-25-02 | no `line-break-system-details` | 152 |
| ps-b | PS-chopin-25-02 | no `\break` before the system details | 152 |
| ps-c | PS-chopin-25-02 | no `\paper` settings but the paper size | 166 |
| ps-d | PS-chopin-25-02 | no staff size | 164 |
| ps-e | PS-chopin-25-02 | ps-a to ps-d together | 172 |
| ps-t | PS-chopin-25-02 | no tuplet overrides | 148, page 1 compressed in two of four files instead of four |
| glad-a | TheGladiator | no `[` `]` on the tremolos of bar 71 | 2, `forced-distance` |

The `TupletBracket` programming errors of PS-chopin-25-02 remain in every
job.

<https://github.com/yzhou216/runner-sandbox/actions/runs/49706933486>,
success: the 46 pieces at e11df9776, which removes the page and system
counts of the two Mendelssohn-BartholdyF pieces (m23-a and nunc-a) and the
beams of the tremolos of TheGladiator (glad-a).  All 46 engrave, `make
check-glyphs` passes, and all 144 MIDI files have the same notes as at
cea390b27.  The warnings are those of cea390b27 without the page warnings of
the two Mendelssohn-BartholdyF pieces and the beam warnings of
TheGladiator.  The comparison with the published MIDI finds the same 19
pieces as run 49487172474; the published file of PS-chopin-25-02 has no
engraved file of the same name.

## Cleanup

The build engraves each file twice, so each page warning of a file counts
twice.  At e11df9776, page 1 of PS-chopin-25-02 is compressed in two files,
a4-chopin-25-02-wfp.ly (1.1 staff spaces) and letter-chopin-25-02-wfp.ly
(5.0), which is 4 warnings "page 1 has been compressed"; the ps-t row above
is one of two files, not two of four.

<https://github.com/yzhou216/runner-sandbox/actions/runs/49711057874>,
success: the 46 pieces with the first version of the cleanup commits, and
PS-chopin-25-02 after the removal of the nonexistent properties with one
group of tuplet overrides removed per job.  All MIDI files are identical
byte for byte to those of e11df9776 in every job.

| Job | Removed from PS-chopin-25-02 | Page 1 compressed |
|---|---|---|
| t-hide | TriolenZahlWeg and TriolenZahl | a4 wfp 1.1, letter wfp 5.0, as before |
| t-hide-keile | as t-hide, but the use in the voice keile stays | as t-hide |
| t-bracket | KlammerWeg | a4 wfp 1.5, letter wfp 5.3 |
| t-dir | TriolenZahlOben and TriolenZahlUnten | letter wfp 4.0 |
| t-offset | the functions Triole and KlammerZahl | as t-hide |
| t-all-keile | all of these, but keile keeps its use | letter wfp 4.1 |
| head | all of these | letter wfp 4.1 |

Without TriolenZahlWeg in the voice keile, the tuplet number of its hidden
note prints over the number of the bass in bar 1 (t-hide against
t-hide-keile).  The cleanup keeps that use and removes only the hiding of
tuplet numbers (as t-hide-keile) and the direction overrides (t-dir), and
leaves the brackets and offsets.  The `TupletBracket` programming errors
remain in every job.

<https://github.com/yzhou216/runner-sandbox/actions/runs/49747672078>,
success: the 46 pieces at 4be474832, e11df9776 with nine cleanup commits.
All 46 engrave, `make check-glyphs` passes, all 144 MIDI files have the
same notes as at cea390b27 and are identical byte for byte to those of
e11df9776.  Warnings cleared against e11df9776:

| Commit | Warnings cleared |
|---|---|
| 8df64a90f chopin-op-10-09-wfi: no staff size | page 3 compressed by 0.2; page 2 compressed by 2.4 instead of 5.0 |
| 68d1c69e6 PS-chopin-25-02: nonexistent properties | 80 beatLength, 48 SeparationItem, 8 forced-distance |
| 4a458c732 PS-chopin-25-02: hiding of tuplet numbers | none |
| 6f0a02c5f PS-chopin-25-02: tuplet directions | page 1 of a4 wfp; letter wfp 4.0 instead of 5.0 |
| c79d96982 EmmettDD/bmh | 2 forced-distance, all |
| e0f3f6262 SorF/O2/sor_op2_2 | 2 number-visibility, all |
| b87def877, 6cb5b9c4c, 4be474832 SousaJP | 2 forced-distance each |

Warnings left: chopin-op-10-09-wfi page 2 compressed; PS-chopin-25-02 page
1 of letter-chopin-25-02-wfp.ly compressed by 4.0 staff spaces, the
`TupletBracket` programming errors, and the deprecated property path
`Score.MetronomeMark.transparent`; and the warnings of the other pieces at
e11df9776 that are not about appearance code.
