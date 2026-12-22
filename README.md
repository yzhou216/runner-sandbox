<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: PS-chopin-25-02 at each of its commits in pull request 1181, with the update to LilyPond 2.26 merged in, engraved with LilyPond 2.26.0

Engraving, on `ubuntu-latest` with LilyPond 2.26.0 and the build of
a53098858d56515a8e546488a7bd7768131e08b7, the head of
<https://github.com/MutopiaProject/MutopiaProject/pull/1181> on
7843fe840, of the state of ChopinFF/O25/PS-chopin-25-02 at each commit
of the pull request that changes it, and of partial variants of those
states.  The workflow comes from mutopia/2026-12-20-fix-1181i, without
its comparisons.

## Variants

Each variant engraves one piece with its files under
`mutopia-states-1181j/variants/VARIANT/ftp` in place of those of the head.

- S05 to S22: the four files of PS-chopin-25-02 at the commit with that
  number in the series of a53098858 (05 is b1534ef64, the parent of
  fe6f516f9; 06 is fe6f516f9; 22 is 06c2c3512), each converted with
  `convert-ly --edit` of LilyPond 2.26.0 from its declared version and
  merged with the update, 8afc7dcf0, by `git merge -Xignore-space-change`
  with the converted files of 06c2c3512 as the base.  `resolve.py`
  resolved the conflicts, where both sides inserted lines at one place
  or the update changed the lines of bars 18 and 19; `chain.py` checks
  that the lines of each state differ from those of the one before as
  the converted files of the commit do.  S22 is the update itself.
- head: the head, the state of 2df28c47a.
- x9a: S08 without the `Y-offset` entries of 18c363347 at bar 20 of the
  wfp files and a4-PS-chopin-25-02-i.ly and bar 23 of
  letter-PS-chopin-25-02-i.ly.
- x9b: S08 with of the 15 entries of 18c363347 only those of bars 26
  and 29 of the wfp files, bar 29 of a4-PS-chopin-25-02-i.ly, and bars
  36 and 39 of letter-PS-chopin-25-02-i.ly.
- x9c: S08 with of those 15 only that of bar 39 of
  letter-PS-chopin-25-02-i.ly.
- x11: S10 without the calls of Text that 7da3b992f removes, except
  those of bars 18 and 19.
- x13a: S12 without the overrides that 54e70768c removes, except the
  one before "smorz." in the i files and the one after it in
  a4-chopin-25-02-wfp.ly.
- x13b: S12 without those overrides except the one after "smorz." in
  a4-PS-chopin-25-02-i.ly.
- x14: S13 without the call of Dynamik before the p of bar 45 of the
  wfp files.
- x23: S22 with the alternative fingerings of the i files in
  KlammerPaar and the calls of Text before them, the diff of ff20ed6ee
  to c960f37a9 reversed.
- x24: S22 without `#(Dynamik .5 -2.4 #t)` before the chord of bar 68
  that carries the pp.
- x4: ChopinFF/O10/10-02-i of 0c76117e7 with the override that it
  removes kept and the music of the voice in braces.
- w53: ChopinFF/O10/chopin-op-10-09-wfi of b1534ef64, with the global
  staff size.
- x5: w53 with the italic override of the text scripts in a
  `\context { \Staff }` block.

## Runs

- 50972623114 (1212171): every variant engraves.  The PDFs of the A4 and
  letter runs of each score are the same, except their `/ID` in head
  and in a4-chopin-25-02-wfp.pdf of S05.  S09 and S10 give the same
  PDFs.  letter-PS-chopin-25-02-i.ly takes 4 pages, compressed, from S05
  to S21, and 5 pages, none compressed, at S22 and head.
- 50972714314 (ab03542, branch mutopia/2026-12-22-heads-1181j): h4 and
  h54, 10-02-i and chopin-op-10-09-wfi of the head.

The figures of the commit messages of the pull request come from these
PDFs, measured between the glyph outlines of the embedded fonts and the
vector paths of the PDFs, as minimum distances in points; a mark at 0
points is in contact.
