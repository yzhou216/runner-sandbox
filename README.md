<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: fixes of the sixth review of pull request 1181 (treewide/syntax), engraved at f7b56c11a with LilyPond 2.26.0

Engraving, on `ubuntu-latest` with LilyPond 2.26.0 and the tooling of
collection-pages (#1176), of the head
f7b56c11ab44c4f5e5cedd7f7393a9b8834bd614 of
<https://github.com/MutopiaProject/MutopiaProject/pull/1181>, rebuilt from
9b9afaa3c for the findings of the review recorded on
<https://github.com/yzhou216/runner-sandbox/tree/mutopia/2026-12-19-review-1181f>,
and of variants of three of its pieces.
`.github/workflows/mutopia-fix-1181f.yml` engraves the variants of
`mutopia-fix-1181f/variants`; each holds a `pieces.txt` and the files that
replace those of `PR_HEAD`.  The scripts `compare*.sh`, `midi-notes.py`,
and `place-warnings.py` come from the branch mutopia/2026-12-17-fix-1181.

- `rebuild3.sh` rebuilds the branch from 9b9afaa3c with
  `fae-comments.py`, which removes the comments on
  `fixed-alignment-extra-space`, and `ps-update.sh` with `ps-edits.py`,
  which regenerate the update of PS-chopin-25-02 to LilyPond 2.26.  It
  expects them under `tools/` of the scratch directory that `SP` names.
- `mkvars.sh` writes the variants n-*.
- `overlap.py` measures, for each pair of adjacent systems of a PDF, the
  gap between the staves, the overlap of their ink, and the clearance
  between their skylines.

## Variants

- n-head: the 46 pieces of the pull request at 9b9afaa3c with the four
  files of PS-chopin-25-02 of the rebuilt head, whose tree is that of
  f7b56c11a.
- n-ka: n-head without the `\arpeggio` of the chord f' as' of bar 68 in
  the two i files of PS-chopin-25-02.
- n-kpp: n-head without the `\once\override DynamicText.self-alignment-X`
  of the pp of bar 68 and its comment.
- n-kf: n-head with `#(Finger -1 .2 #t)` before the chord f' as' of bar
  68 in the two i files.
- n-kfae: n-head with the `fixed-alignment-extra-space` entries and the
  comments on them that 008b097fc removes.
- n-y39: n-head with the `Y-offset` entry of bar 39 of
  letter-PS-chopin-25-02-i.ly.
- n-ss: ChopinFF/O10/chopin-op-10-09-wfi with
  `#(set-global-staff-size 19)`.
- final: the 46 pieces at f7b56c11a, with no file replaced.

## Runs

- 50567557547 (ca82623): n-head, n-ka, n-kpp, n-kf, n-kfae, n-y39,
  n-ss, with the tooling at 41b7e30a6.  Every piece engraves, and
  `check-glyphs` and `check-pieces` pass; every MIDI file is identical
  to that of 2a01ead38 and has the notes of cea390b27.  In n-head every
  fingering of bar 68 is clear of the bar line and the arpeggio, and the
  pp is clear of the arpeggio.  n-ka puts the 1 of f' as' on the
  arpeggio and the 5 and 1 of f, c' on the bar line, n-kf the 2 and 1
  of f' as' on the bar line, and n-kpp the pp on the arpeggio.  The PDFs
  of n-kfae are those of n-head.  In n-y39 the system of bar 39 is 32.0
  points under the system above.  n-ss compresses page 3 of the A4
  score by 0.2 staff spaces and page 2 of the letter score by 5.0.
- 50568997456 (3f7a9a7): final, with the tooling at ee7e93cc0, the head
  of #1176.  All 46 pieces engrave, `check-glyphs` and `check-pieces`
  pass, and every MIDI file is identical to that of 2a01ead38 and has
  the notes of cea390b27.  Every file of the build is that of n-head,
  and that of the head job of 50507333032 except the three archives of
  PS-chopin-25-02, whose i files print the fingerings 5 and 1 of f, c'
  in bar 68 4.5 and 5.0 points further left, from the kept
  `#(Finger -1 0 #t)`.  The warnings are those of 50507333032.
