<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: pull request 1181 (treewide/syntax) with the alternative fingerings of PS-chopin-25-02 in \parenthesize, engraved with LilyPond 2.26.0 and the build of master

Engraving, on `ubuntu-latest` with LilyPond 2.26.0 and the build of
master of <https://github.com/MutopiaProject/MutopiaProject> at
ced93cfb17f53075114cbd4e4e7d9d9505da7047, which engraves the pieces
itself, of the 46 pieces of the earlier records of
<https://github.com/MutopiaProject/MutopiaProject/pull/1181>.  The
workflow and the scripts come from the branch
mutopia/2026-12-20-rebase-1181.

`mutopia-fix-1181h/head` is a snapshot of the piece directories of
f1ed675cb79a316fe275ffda4cdb9a80804db61d, a local rewrite of 81cd48a21
whose update ff20ed6ee (now b34cbd846) writes the alternative fingerings
of bars 18, 43, 45, and 63 of the two i files of
ChopinFF/O25/PS-chopin-25-02 as `-\parenthesize _1` and removes the
markup KlammerPaar, the four calls `#(Text -.4 2 #t)` before it, and its
definition.  Only the tree of PS-chopin-25-02 differs from that of
81cd48a21.  It was not pushed to the pull request.

## Runs

- 50685285169 (e781f83): variant final, the snapshot.  Every piece
  engraves, `check-glyphs` and `check-pieces` pass, every MIDI file is
  identical to that of 2a01ead38 and has the notes of cea390b27.  Of the
  230 files of variant final of run 50652835463 (81cd48a21), only the
  three archives of PS-chopin-25-02 differ: its sources, in the two i
  files, and the A4 and letter archives of PDFs, in
  a4-PS-chopin-25-02-i.pdf and letter-PS-chopin-25-02-i.pdf.  The four
  fingerings print in parentheses.  a4-PS-chopin-25-02-i.pdf keeps its
  pages and gains only the parentheses.  letter-PS-chopin-25-02-i.pdf
  takes 4 pages instead of 5, and LilyPond compresses pages 1, 3, and
  4 by 8.0, 14.1, and 9.1 staff spaces, 12 warnings in the two runs:
  on these pages 59 marks touch something against 8 before, among them
  the parenthesized 2 of bars 43 and 45 on hairpins.
- 50685997563 (f07f381): variants nb17 and nb36, the snapshot without
  the `\break` before bar 17 or before bar 36 of
  letter-PS-chopin-25-02-i.ly.  Both engrave PS-chopin-25-02 without
  warnings, on 5 pages, with the MIDI files of the snapshot.  nb17 keeps
  the line and page breaks of run 50652835463; nb36 changes the line
  breaks after bar 32.  In both, the p of bar 45, which
  `#(Dynamik 0 4.4 #t)` raises 4.4 staff spaces, prints on the beam of
  the treble staff.
- 50688965773 (25aa4c9): variant nb17d, nb17 without
  `#(Dynamik 0 4.4 #t)` before the p of bar 45.  PS-chopin-25-02
  engraves without warnings, on 5 pages with the line and page breaks
  of run 50652835463, with the MIDI files of the snapshot.  Measured on
  ink against run 50652835463, letter-PS-chopin-25-02-i.pdf differs
  only in the four parenthesized fingerings, which keep at least 2.40
  points from beams, 4.43 from stems, and 2.20 from other lines, and in
  the p of bar 45, which prints 2.6 points further right and 2.5 points
  higher, clear of the beam.  The same as nb17d of a local LilyPond
  2.26.0, whose scan is identical.

The ink scans of `inkscan.py` and `parens.py` of the session (kept
outside this branch) render the text alone and each class of drawing
alone at 8 or 10 pixels per point and measure the distance from the
connected ink of each mark to each.
