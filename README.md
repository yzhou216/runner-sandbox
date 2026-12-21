<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: pull request 1181 (treewide/syntax) without the break before bar 17 and the offset of the p of bar 45 of letter-PS-chopin-25-02-i.ly, engraved with LilyPond 2.26.0 and the build of master

Engraving, on `ubuntu-latest` with LilyPond 2.26.0 and the build of
master of <https://github.com/MutopiaProject/MutopiaProject> at
ced93cfb17f53075114cbd4e4e7d9d9505da7047, which engraves the pieces
itself, of the 46 pieces of the earlier records of
<https://github.com/MutopiaProject/MutopiaProject/pull/1181>.  The
workflow and the scripts come from the branch
mutopia/2026-12-20-fix-1181h.

`mutopia-fix-1181i/head` is a snapshot of the piece directories of
d02faf2009929ded6b13c8e64e8f67b72ccd3195, the new head of the pull
request: f1ed675cb of mutopia/2026-12-20-fix-1181h with two commits
before the update of ChopinFF/O25/PS-chopin-25-02, which remove from
letter-PS-chopin-25-02-i.ly the `\break` before bar 17 and the call
`#(Dynamik 0 4.4 #t)` before the p of bar 45, and the update
regenerated.  Only the tree of PS-chopin-25-02 differs from that of
f1ed675cb, in that file only, and its file is the same as that of
variant nb17d of run 50688965773.  ee3eadb76 and 007587d02 have the same
tree as d02faf200.

## Runs

- 50719361604 (4812672): variant k17, the snapshot (then of ee3eadb76)
  with the `\break` before bar 17.  PS-chopin-25-02 engraves, and
  LilyPond compresses pages 1, 3, and 4 of letter-PS-chopin-25-02-i.ly
  by 8.0, 14.1, and 9.1 staff spaces, 12 warnings in the A4 and letter
  runs.  The score takes 4 pages, and 58 texts and fingerings touch
  staff lines, stems, beams, slurs, or other lines, against 8, all
  fingerings of bars 67 and 68, in nb17d.  Its PDFs are those of
  f1ed675cb (run 50685285169) except letter-PS-chopin-25-02-i.pdf,
  which differs on ink only in the p of bar 45.  The MIDI files are
  those of 2a01ead38.
- 50720648973 (04fbef8): variant final, the snapshot of 007587d02.
- 50722382011 (8e4db8b): variant final, the snapshot of d02faf200.  Every
  piece engraves, `check-glyphs` and `check-pieces` pass, every MIDI
  file is identical to that of 2a01ead38 and has the notes of
  cea390b27, and the status and warnings of each piece are those of run
  50652835463 (81cd48a21); PS-chopin-25-02 has none.  Every file is the
  same byte for byte as in run 50720648973.  Of the 230 files of run
  50652835463, only the three archives of PS-chopin-25-02 differ: its
  sources, in the two i files, and the A4 and letter archives of PDFs,
  in a4-PS-chopin-25-02-i.pdf and letter-PS-chopin-25-02-i.pdf, which
  are those of variant nb17d.  Their line and page breaks are the
  same.  The four alternative fingerings print in the parentheses of
  `\parenthesize` instead of the markup KlammerPaar, the staves of the
  systems that hold bars 18, 43, 45, and 63 are 2.5 to 10.1 points
  closer, the other systems of those pages move up or down by up to
  10.1 points, and in letter-PS-chopin-25-02-i.pdf the p of bar 45
  takes the offset of bar 16.  Every other glyph and drawing is in
  place relative to its staff.

The ink scans (kept outside this branch) render each class of drawing
and the glyphs alone at 8 or 10 pixels per point and measure the
distance from the ink of each mark and each hairpin line to each.
