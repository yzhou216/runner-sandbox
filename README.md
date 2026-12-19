<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: independent review of pull request 1181 (treewide/syntax) at 9b9afaa3c with LilyPond 2.26.0 and 2.16.2

Engraving of the head 9b9afaa3cfe4bba985eafc6ab7e7ac8a932b8f21 of
<https://github.com/MutopiaProject/MutopiaProject/pull/1181> and of
variants of four of its pieces with LilyPond 2.26.0 and the tooling of
collection-pages (#1176) at df3e947245f599eecf6abd2f9e1c26134ae92107, and
of two pieces at the base 37e804ce2 with LilyPond 2.16.2, on
`ubuntu-latest`.  `.github/workflows/mutopia-review-1181f.yml` engraves
the variants of `mutopia-review-1181f/variants`; each holds a
`pieces.txt` and the files that replace those of the pull request.
`.github/workflows/mutopia-review-1181f-216.yml` engraves with LilyPond
2.16.2 and lists the font of each text span (`fonts.py`).  The scripts
`compare*.sh`, `midi-notes.py`, and `place-warnings.py` come from the
branch mutopia/2026-12-17-fix-1181.

## Variants

- head: the 46 pieces of the pull request.
- r-f1, r-f2: PS-chopin-25-02 with only `#(Finger -1 0 #t)` or only
  `#(Finger -1 .2 #t)` of bar 68 restored in the two i files.
- r-y11: PS-chopin-25-02 with the 15 `Y-offset` entries of 83ee71436
  restored except the first of page 2 of each file.
- r-k7: PS-chopin-25-02 with the 7 of those entries that print clear in
  variant e-ky17 of run 50458009352 restored: bars 26 and 29 of the wfp
  files, bar 29 of a4-PS-chopin-25-02-i.ly, and bars 36 and 39 of
  letter-PS-chopin-25-02-i.ly.
- r-fp: ChopinFF/O10/10-02-i with the fingering override that 383f8abe5
  removes kept, the music of the voice in braces.
- r-it: ChopinFF/O10/chopin-op-10-09-wfi with the italic text scripts that
  1b0e8ce62 removes kept in a `\context { \Staff ... }` definition.

## Runs

- 50507333032 (6064822): head, r-f1, r-f2, r-y11.  All 46 pieces
  engrave, `check-glyphs` and `check-pieces` pass, every MIDI file is
  identical to that of 2a01ead38 and has the notes of cea390b27, and the
  PDFs of PS-chopin-25-02 are those of e-fin.  In
  a4-PS-chopin-25-02-i.ly, r-f1 prints the fingerings of f, c' in bar 68
  4.2 points from the bar line and 5.6 from the arpeggio, against 8.7 and
  1.2 at the head, and the letter file likewise; r-f2 prints the
  fingerings 2 and 1 of f' as' on the bar line.  In r-y11 the system of
  bar 23 of the wfp files is 24.5 and 20.0 points under the system above,
  that of bar 26 of a4-PS-chopin-25-02-i.ly stays at 20.1, and page 2 of
  letter-PS-chopin-25-02-i.ly is that of the head.
- 50510891601 (b0d9ad0): r-k7.  The first kept entry of each file places
  its system 19.6 and 12.6 (wfp, bar 26), 20.3 (a4 i, bar 29), and 33.2
  points (letter i, bar 36) under the system above, and slurs and pedal
  marks cross.
- 50512193677 (91c238b): r-fp.  Same MIDI and warnings as the head; 24
  fingering glyphs of page 4 move toward the notes, one fingering 3
  prints inside the staff, 1.0 point from its stem.
- 50512193785 (91c238b): LilyPond 2.16.2.  The `\layout` line
  `\context Staff \override TextScript #'font-shape = #'italic` parses
  and prints the text scripts in italics, as a context definition does;
  without it they print upright.
- 50538441924 (f4ae23a): r-it.  Text scripts in italics; same warnings
  and MIDI as the head, staves within 0.1 point of the head.
- 50538441968 (f4ae23a): repeat of the LilyPond 2.16.2 run, cancelled.
