<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: pull request 1181 (treewide/syntax) after the fixes of its seventh review, engraved at 4239ddc6f with LilyPond 2.26.0

Engraving, on `ubuntu-latest` with LilyPond 2.26.0 and the tooling of
collection-pages (#1176) at b792a972196f4825f174c47e59e4c0022a622bb4,
of the head 4239ddc6f053f76cc9ac3565b22044000a519abb of
<https://github.com/MutopiaProject/MutopiaProject/pull/1181>, which
removes the pp override of bar 68 from letter-chopin-25-02-wfp.ly.
The workflow and the scripts under `mutopia-fix-1181g` come from the
branch mutopia/2026-12-20-review-1181g; the workflow also downloads
the build of the run that FINAL_RUN names and compares it with its own.

## Runs

- 50621746142 (3ed9174): the 46 pieces at 4239ddc6f, with no file
  replaced, compared with run 50594416372 (f7b56c11a, the same
  tooling).  Every piece engraves, and `check-glyphs` and
  `check-pieces` pass.  Every MIDI file is identical to that of
  2a01ead38 and has the notes of cea390b27.  Of the 230 files of the
  build, only the three archives of PS-chopin-25-02 differ from run
  50594416372: in the sources, letter-chopin-25-02-wfp.ly, and in the
  A4 and letter archives of PDFs, letter-chopin-25-02-wfp.pdf, whose
  last page differs only in the pp of bar 68.  That PDF is identical
  to that of variant n-kpp of run 50567557547.  The warnings and the
  comparison with the published MIDI files are those of 50594416372.
- 50622774600 (7ccd104): variant at, PS-chopin-25-02 at 4239ddc6f
  without `#(Text -1 -.6 #t)` before "a tempo" of bar 58 in
  a4-chopin-25-02-wfp.ly and letter-chopin-25-02-wfp.ly, compared
  with run 50621746142.  Only "a tempo" moves, one staff space right
  and 0.6 staff spaces up, and its "p" no longer crosses the slur.
  The MIDI files are those of 2a01ead38.
