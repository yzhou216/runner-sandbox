<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: pull request 1181 (treewide/syntax) rebased onto master ced93cfb1, engraved with LilyPond 2.26.0 and the build of master

Engraving, on `ubuntu-latest` with LilyPond 2.26.0 and the build of
master of <https://github.com/MutopiaProject/MutopiaProject> at
ced93cfb17f53075114cbd4e4e7d9d9505da7047, which engraves the pieces
itself, of the 46 pieces of the earlier records of
<https://github.com/MutopiaProject/MutopiaProject/pull/1181>: the 44
pieces of the pull request and MozartWA/KV349/zufriedenheit and
zufriedenheit-piano, which master engraves since a7a4cb420.  The
workflow and the scripts come from the branch
mutopia/2026-12-20-fix-1181g.

`mutopia-rebase-1181/head` is a snapshot of the piece directories of
cec4358a7, the rebased head with the commit that removes
`#(Text -1 -.6 #t)` before "a tempo" of bar 58 from the two wfp files
of ChopinFF/O25/PS-chopin-25-02.  The job checks the Git tree of each
piece directory against `trees.txt`.  The pull request was pushed as
81cd48a21070d5e4456c2cdeb176db0fe0e3392f, whose tree is that of
cec4358a7: only the message of that commit differs.

## Runs

- 50652835463 (cc5aa36): variant final, the snapshot, and variant old,
  the pieces of 4239ddc6f, the head before the rebase, both on master
  ced93cfb1.  Every piece engraves, and `check-glyphs` and
  `check-pieces` pass.  Every MIDI file is identical to that of
  2a01ead38 and has the notes of cea390b27.  Variant old gives each of
  the 230 files of run 50621746142 (4239ddc6f with the tooling of #1176
  at b792a972) byte for byte.  Variant final differs from it in six
  files: the three archives of PS-chopin-25-02, whose PDFs differ only
  in a4-chopin-25-02-wfp.pdf and letter-chopin-25-02-wfp.pdf, the same
  byte for byte as those of variant at of run 50622774600; the source
  archives of the two KV349 songs (poet field of a7a4cb420); and the
  published StColumba.ly (`mutopiatitle = \title` removed by
  a7a4cb420).  The warnings are those of run 50621746142.
- 50654752696 (123e831): variant kp, PS-chopin-25-02 of the snapshot
  without the four `#(Text -.4 2 #t)` before `\KlammerPaar` (bars 18,
  43, 45, and 63) in the two i files.  The engrave job succeeded; the
  compare job failed because download-artifact extracts a single
  matching artifact without a subdirectory, and the comparison was
  made locally.  Only the eight parentheses of each i file move: they
  no longer touch the beams, and print below the alternative
  fingerings instead of around them.  The MIDI files are those of the
  snapshot.
