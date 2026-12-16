<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of pull request 1182, the layout code behind the warnings of BWV1041 and Sym9, the engraving of master and the reviewed branch with LilyPond 2.26.0, and the comparison of the reworked commits with the branch before them

Pull request 1182
<https://github.com/MutopiaProject/MutopiaProject/pull/1182>, branch
`treewide/other-1` of MutopiaProject/MutopiaProject, fixes the engraving
of 14 pieces with LilyPond 2.26.0.  `.github/workflows/mutopia-review-1182.yml`
runs on `ubuntu-latest` with Nix from `cachix/install-nix-action`: it
checks out the tooling of the `collection-pages` branch at 0995ba90c, puts
the files of the pieces in place, those of master at 37e804ce2 or the
snapshot in `mutopia-review-1182/ftp/`, deletes dangling symbolic links,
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
| 49705888878 | snapshot at aa42d1177, and the variants b1 to b3 of BWV1041 and s1 to s4 of Sym9 | branch failed on the dangling `Makefile` link of Czerny_Op_821_No_019 after it engraved the other 13 pieces.  b1, removing the `line-break-permission` and `page-break-permission` overrides, clears the four page compressions of BWV1041; b2 and b3 change nothing more.  s1 clears the page compressions of Sym9, s2 the line breaking and Hairpin warnings |
| 49708027851 | s2 and n01 to n14, each removing one override of commonConductor in Sym9 | n08 failed on its own check, which matched `CombineTextScript.whiteout`; its engraving shows that `TextScript.whiteout` gives the 104 "Found infinity or nan" |
| 49709319573 | n08 with a fixed check, and n15 | n08 and n15 leave only "decrescendo too small" and "Going back in MIDI time" |
| 49710202305 | t4 and t5 | `\scoreBreak` gives the four Hairpin programming errors, `\partPageBreak` none |
| 49711539406 | master at 37e804ce2, and the snapshot at 7efe06816 | master 0 of 14 engraved, a failure; branch 14 of 14 engraved, check-glyphs passes, 7 of 14 pieces with the same notes as the published MIDI in every file, and all 61 MIDI files with the same note events as the branch at bb1ae4a65 (run 49487278585 of `mutopia/2026-12-14-other-1`) |
| 49803485196 | b8c5f7cda, and the snapshot at 71ffc6aa1, the reworked commits | both builds 14 of 14 engraved, check-glyphs passes; all 61 MIDI files with the same note events and all 114 PDF files with the same pages; warnings the same but for the removed settings of nonexistent properties: 2 forced-distance in AdamA/minuit_chretiens, 8 rehearsalMarkAlignSymbol and 4 tupletNumberFormatFunction in CouperinF/ArtDeToucherLeClavecin, 16 beatLength and 10 forced-distance in HandelGF/HWV361/hwv361 |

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
