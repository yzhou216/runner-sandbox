<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: engraving of the 14 pieces of the other-1 list with LilyPond 2.26.0, master against the fix branch, with MIDI notes compared to the published files

`mutopia-other-1/ftp/` is a snapshot of the 14 pieces of
`mutopia/lists/other-1.tsv` on the `treewide/other-1` branch of
MutopiaProject/MutopiaProject, pull request 1182
<https://github.com/MutopiaProject/MutopiaProject/pull/1182>.
`.github/workflows/mutopia-other-1.yml` runs on `ubuntu-latest` with Nix
from `cachix/install-nix-action`: it checks out the tooling of the
`collection-pages` branch at a4f174ed9, puts the files of the pieces in
place, either those of master at 386c76044 or the snapshot, and runs
`make check-pieces check-glyphs` in `nix develop`, with LilyPond 2.26.0.
`mutopia-other-1/compare-midi.sh` then compares the notes of each MIDI
file with the one that mutopiaproject.org publishes, with
`mutopia-other-1/midi-notes.py`.

## Runs

| Run | Files | Outcome |
|---|---|---|
| 49280649793 | master 386c76044 | 0 of 14 engraved |
| 49282525034 | branch at 8dae8cdaf | 11 of 14 engraved; ArtDeToucherLeClavecin not yet fixed, Sym9 failed on `page-breaking-system-system-spacing #'basic-distance`, hwv361 aborted |
| 49329994462 | branch at 6a06c683f, and a probe job | 13 of 14 engraved, hwv361 aborted.  Probe: hwv361 engraves when the `\pageBreak` at the start of movement III is removed or moved, not when only the `\noPageBreak` at the start of movement IV is; minuit_chretiens gets its lyric extenders with `associatedVoice`; bach-bwv1041-midi.ly has the same notes as the three published MIDI files of BWV1041 |
| 49389851991 | branch at 334a00609, and a probe job | 14 of 14 engraved.  Probe: reduction of HWV361-violin.ly to 12 lines that still abort, in 1129 runs |
| 49391375213 | branch at ee99ec150 | cancelled by the next push |
| 49391678703 | branch at 6c36f4849 | 14 of 14 engraved, check-glyphs passes, 7 of 14 pieces with the same notes as the published MIDI in every file |
| 49487278585 | branch at bb1ae4a65, after the removal of the appearance code that the branch wrote, following doc/engraving.texi of the `contributing` branch | 14 of 14 engraved, check-glyphs passes, the note events of all 61 MIDI files the same as at 6c36f4849, 7 of 14 pieces with the same notes as the published MIDI in every file |

The `evidence-branch` and `evidence-master` artifacts hold the make log,
the LilyPond log and metadata of each piece, `dist/ftp` of the pieces, and
`logs/midi.txt`, `logs/midi.tsv`, and `logs/notes/` of the comparison.
The `evidence-probe` artifacts hold the inputs and outputs of the probes.

## Notes that differ from the published MIDI at 6c36f4849 and bb1ae4a65

- BWV1041: the build engraves bach-bwv1041-part-violin-solo.ly, which has
  no `\midi`; bach-bwv1041-midi.ly has the same notes as the published
  files (run 49329994462).
- minuit_chretiens, lvb_sonate_111_1, ArtDeToucherLeClavecin: notes at
  grace notes.  LilyPond 2.26 times grace notes differently and sounds
  grace notes that repeat a pitch still sounding.  In preludes 5 and 7 of
  ArtDeToucherLeClavecin, a voice also sounds 1/64 to 23/96 of a quarter
  later after some appoggiaturas.
- vanduyse1 and movements I and II of hwv361: 2, 1, and 1 notes where a
  voice strikes a pitch that another voice of the staff holds.
- Sym9: in the first movement, two trombone voices strike E3 at the same
  moment, for which LilyPond 2.26 writes one note.

## The abort of hwv361

On master, LilyPond 2.26.0 aborts on HWV361-score.ly and
HWV361-violin.ly, whose movement III begins with `\pageBreak`:

```
$ lilypond -dno-point-and-click HWV361-violin.ly
Fitting music on 3 or 4 pages...lilypond: page-breaking.cc:1125: void Page_breaking::line_divisions_rec(vsize, const Line_division&, const Line_division&, Line_division*): Assertion `my_index == 0' failed.
Aborted (core dumped)
```

This is LilyPond issue 6175
<https://gitlab.com/lilypond/lilypond/-/issues/6175>, a `\pageBreak` at
the start of a score with a title, fixed in LilyPond 2.27.5 and not in
2.26, so no new report is needed.  The reduction of run 49389851991 ends
with a top-level markup followed by a score that begins with
`\pageBreak`, as in that issue.  The fix branch removes the two page
breaks.
