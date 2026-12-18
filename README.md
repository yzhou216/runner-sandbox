<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: pull request 1182 with LilyPond 2.26.0, the layout code behind the warnings, compressed pages, and collisions of BWV1041, ArtDeToucherLeClavecin, Sym9, and minuit_chretiens, one setting per variant, and the engraving of the branch before and after the fixes of three reviews

Pull request 1182
<https://github.com/MutopiaProject/MutopiaProject/pull/1182>, branch
`treewide/other-1` of MutopiaProject/MutopiaProject, fixes the engraving
of 14 pieces with LilyPond 2.26.0.  `.github/workflows/mutopia-review-1182.yml`
runs on `ubuntu-latest` with Nix from `cachix/install-nix-action`: it
checks out the tooling of the `collection-pages` branch at 0995ba90c, puts
the files of the pieces in place, those of an `old` commit (master at
37e804ce2, then b8c5f7cda, then 71ffc6aa1) or the snapshot in
`mutopia-review-1182/ftp/`, deletes dangling symbolic links,
runs `mutopia-review-1182/variants/VARIANT.sh` if there is one, and runs
`make check-pieces check-glyphs` in `nix develop`.
`mutopia-review-1182/compare-midi.sh` then compares the notes of each MIDI
file with the one that mutopiaproject.org publishes, with
`mutopia-review-1182/midi-notes.py`.

The tooling copies the files of a piece with `cp --dereference`, which
fails on a symbolic link whose target is missing.  `collection-pages`
removes the `Makefile` links of the pieces and their target
`UsefulScripts/Makefile.single_ly`, so the `Makefile` link of
Czerny_Op_821_No_019, which master and the snapshot still have, dangles.
Run 49711539406 deletes such links before it engraves.

## Runs

| Run | Files | Outcome |
|---|---|---|
| 49705888878 | snapshot at aa42d1177, and the variants b1 to b3 of BWV1041 and s1 to s4 of Sym9 | branch failed on the dangling `Makefile` link of Czerny_Op_821_No_019 after it engraved the other 13 pieces.  b1, removing the `line-break-permission` and `page-break-permission` overrides, clears the four page compressions of BWV1041; b2 and b3 change nothing more.  s1, removing the `page-break-permission` override of the parts, clears the "compressing over-full page" warnings of Sym9, but distances between systems below `system-system-spacing.basic-distance = #18` remain on most part pages; s2 clears the line breaking and Hairpin warnings |
| 49708027851 | s2, n01 to n14, each removing one override of commonConductor in Sym9, and t1 to t3, each s1 and one removal | n08, removing `TextScript.whiteout`, failed on its own check, which also matched `CombineTextScript.whiteout`, and did not engrave.  t1, without the `system-count` settings, clears the line breaking warnings; t2, with `\partPageBreak` and `\scoreBreak` empty, the Hairpin programming errors; t3, without the other explicit breaks, neither.  All the others keep the 104 "Found infinity or nan" |
| 49709319573 | n08 with a fixed check, and n15 | n08 and n15 leave only "decrescendo too small" and "Going back in MIDI time" |
| 49710202305 | t4 and t5 | `\scoreBreak` gives the four Hairpin programming errors, `\partPageBreak` none |
| 49711539406 | master at 37e804ce2, and the snapshot at 7efe06816 | master 0 of 14 engraved, a failure; branch 14 of 14 engraved, check-glyphs passes, 7 of 14 pieces with the same notes as the published MIDI in every file, and all 61 MIDI files with the same note events as the branch at bb1ae4a65 (run 49487278585 of `mutopia/2026-12-14-other-1`) |
| 49803485196 | b8c5f7cda, and the snapshot at 71ffc6aa1, the reworked commits | both builds 14 of 14 engraved, check-glyphs passes; all 61 MIDI files with the same note events and all 114 PDF files with the same pages; warnings the same but for the removed settings of nonexistent properties: 2 forced-distance in AdamA/minuit_chretiens, 8 rehearsalMarkAlignSymbol and 4 tupletNumberFormatFunction in CouperinF/ArtDeToucherLeClavecin, 16 beatLength and 10 forced-distance in HandelGF/HWV361/hwv361 |
| 49973691131 | snapshot of the 14 pieces at 71ffc6aa1 with the BWV1041 break permission overrides, the eight Sym9 `system-count` settings, `\scoreBreak` with all its uses, and `page-breaking-system-system-spacing.basic-distance = #12` put back, and the variants b0, b4, b5, p0, p1, p2, f4, p1f4, p2f4, p12f4, y1, y2, y12, and c0 to c3 | b4, without the `page-break-permission` override of BWV1041, ends its four compressions; b5, without the `line-break-permission` override, does not.  p2, without the `system-count = 4` of the cymbal in the fourth movement of Sym9, clears both line breaking warnings; p1, without the `system-count = 5` of the timpani, neither.  f4, without the four `\scoreBreak` of the fourth movement, clears the four Hairpin programming errors.  Without `system-system-spacing.basic-distance = #18` (y1, y2, y12) 2 A4 and 6 Letter part pages of Sym9 stay below the default 12.  c1, c2, and c3, `\pageBreak` in place of the five `\newChapter`, of the two `\newPage`, or between the title and the preface of ArtDeToucherLeClavecin, each end the compression of page 1 and the overlap of the preface and the footer |
| 50016401574 | 71ffc6aa1, and the snapshot at b6768a546, the branch after the fixes of the second review | both builds 14 of 14 engraved; page 5 of the score of the third movement of Sym9 is compressed without a warning in the snapshot, 7.9 staff spaces in A4 and 8.8 in Letter, below the basic distance of 9 |
| 50018381828 | m3, the snapshot at b6768a546 without the three `\scoreBreak` of the third movement of Sym9 | no compressed page in the score of the third movement; the same warnings and MIDI note events |
| 50069164804 | 71ffc6aa1, and the snapshot at 0778deb0f, the branch after the fixes of the second review and m3 | both builds 14 of 14 engraved, check-glyphs passes; all 61 MIDI files with the same note events, 72 of 114 PDF files with the same pages; warnings the same but for the 4 of page 1 of ArtDeToucherLeClavecin, which 0778deb0f no longer gives; 7 of 14 pieces with the same notes as the published MIDI in every file in both builds; bach-bwv1041-midi.ly of 0778deb0f has the same onsets and pitches as the three published files of BWV1041 |
| 50189981318 | snapshot at 5f3fe3030, and the variants k0, g1 to g4, cp, ct6 to ct1c, z9, zc, zmf, zms, zd1, and zd6 | k0 failed on its own check, a `git diff` that compared the tooling tree with the snapshot; the compare job had no base |
| 50191133298 | the same with k0 fixed | g3, without the third `\scoreBreak` of the fourth movement of Sym9, before rehearsal mark 9 in bar 214, clears the four Hairpin programming errors; g1, g2, and g4 clear none and change only the number of pages of the score of the fourth movement.  cp, without the `\vspace #10` at the top of the preface of ArtDeToucherLeClavecin, ct6, ct5, ct3a, ct10, and ct3b each end the compression of page 1 and the overlap of the preface and the footer; ct1a, ct1b, and ct1c do not.  z9, zc, zmf, zms, zd1, and zd6, each without a setting that LilyPond 2.26 lacks or ignores, give the same pages, MIDI note events, and warnings, but that zmf no longer gives the two `Stem.flag-style` deprecation warnings |
| 50270881165 | snapshot at 8f67cd663, the branch after the fixes of the third review | engraved 14 of 14; the compare job failed, as it looked for the artifact of the build one directory too deep |
| 50272097324 | the same with the compare job fixed | 14 of 14 engraved, check-glyphs passes; against 0778deb0f in run 50069164804, all 61 MIDI files with the same note events and 108 of 114 PDF files with the same pages; the files of ArtDeToucherLeClavecin and the scores of the third and fourth movements of Sym9 differ; `dist` is byte for byte that of run 50270881165 |
| 50322255415 | k0 and zx, minuit_chretiens at 8f67cd663 as it is and without the `TextScript` extra-offset override of the cresc. of bar 23 at line 200 | in k0 the cresc. prints over the lyric syllable "teur", page 2 of A4 and page 3 of Letter; in zx it moves 10.5 staff spaces down, between the staves of the piano, where three stems of the triplet that crosses between them cross it.  The same MIDI note events, warnings, and distances between staves |

7efe06816 removes from BWV1041 the two break permission overrides and from
Sym9 the `page-break-permission` override of the parts, the eight
`system-count` settings, `\scoreBreak` and its uses, and the
`TextScript.whiteout` override.  At 7efe06816 Sym9 warns about the layout
only "crescendo too small" once, "decrescendo too small" three times, and
"programming error: Going back in MIDI time" four times, and BWV1041 not
at all.

Each `evidence-VARIANT` artifact holds the make log, the LilyPond log and
metadata of each piece, `dist/ftp` of the pieces, `logs/variant.diff`, and
`logs/midi.txt`, `logs/midi.tsv`, and `logs/notes/` of the comparison.

## Rework of the commits

The commits of the pull request were reworked so that each commit does
one thing and no commit removes or changes a line that an earlier commit
of the pull request adds.  The tree at 71ffc6aa1 differs from b8c5f7cda
in the settings of nonexistent properties that it removes, in bar 4 of
the violin of HWV361, where `cis` without the `beatLength` setting is
an eighth as `cis8` was, and in `trCueWhile` of Sym9, which keeps the
name `mc` and `$mc` of its argument.  From commit f0ba20a1, the workflow
engraves b8c5f7cda as `old` and the snapshot in
`mutopia-review-1182/ftp` as `new`, and its compare job runs
`mutopia-review-1182/compare-builds.sh`.  That script compares the
warnings of LilyPond with the scratch directory and line numbers taken
out, the note-on and note-off events of each MIDI file with their ticks,
channels, keys, and velocities, with `mutopia-review-1182/midi-events.py`,
and the pages of each PDF rendered with pdftoppm at 50 dpi in gray.
The `compare` artifact holds `compare.tsv`, the warnings of each build
and their difference, and the MIDI comparisons.

## Fixes of the second review

From commit 046e678a, a `lilypond` wrapper writes `== lilypond` and the
arguments of each run to the log of the piece, and a step lists each
warning with its paper size and output.  The variants of run 49973691131
each remove or add one setting to a snapshot of the pieces at 71ffc6aa1
with the removed layout code put back.  From commit 70eace06, the
workflow engraves 71ffc6aa1 as `old` and the snapshot as `new`, and
engraves bach-bwv1041-midi.ly of BWV1041, which the build does not, and
compares its notes with the published MIDI.  Compressed pages were
measured outside the runs from the PDFs of the `evidence` artifacts with
pymupdf, as distances between the centre lines of consecutive staves
below the basic distance of the layout.

## Fixes of the third review

From commit 76da6079, the workflow uses the tooling of `collection-pages`
at 00955a7d7, which passes the paper size as
`--define-default=paper-size=` and writes the metadata of each piece to
`build/meta/*.scm`, which `compare-builds.sh` and `compare-midi.sh` now
also read.  The snapshot at 5f3fe3030 puts back the three `\scoreBreak` of
the third movement and the four of the fourth movement of Sym9 and leaves
out the `\pageBreak` of ArtDeToucherLeClavecin; each variant of run
50191133298 removes one break, spacer, or setting.  From commit f8caa1c8,
the workflow engraves the snapshot at 8f67cd663 and compares it with the
`evidence-new` artifact of run 50069164804, and from commit 45bdd8cf it
tests one override of minuit_chretiens.

Distances between staves were measured outside the runs from the PDFs
with pymupdf, between the centre lines of consecutive staves, split into
distances within a system, where a system start bar or bracket joins the
two staves, and between systems.  Text that another text overprints and
text that a bar line, span bar, or stem crosses, unless a white box drawn
after it covers the crossing, were found from the boxes of the characters
and the lines of each page.
