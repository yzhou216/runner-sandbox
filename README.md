<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: PS-chopin-25-02 at each commit of the ninth revision of pull request 1181, and the final build and strict check of its head, with LilyPond 2.26.0

Engraving, on `ubuntu-latest` with LilyPond 2.26.0 and the build of
5e76624e413bb736e55ad7410323996fb3db466e, whose tree is that of the new
head d0a44cd2a1dd62144ad05287d887e7b1bf84bc3d of
<https://github.com/MutopiaProject/MutopiaProject/pull/1181>, of the
state of ChopinFF/O25/PS-chopin-25-02 at each commit of the new series
that changes it, and of partial variants of those states; and the final
build of the 44 pieces of the pull request at the old and new heads, and
`make --keep-going check LC_ALL=C` on the merge of the new head into
strict-ci at f5149dc9d.  The commits that are not on GitHub come in
through `mutopia-fix-1181/series.bundle`, whose prerequisites are
cfc435f32 and f5149dc9d.

## Variants

Each variant engraves one piece with its files under
`mutopia-fix-1181/variants/VARIANT/ftp` in place of those of the build.

- S10 to S24: the four files of PS-chopin-25-02 at the commit with that
  number in the series of d0a44cd2a (10 is 22cb76bb4, 11 is 02b04418f,
  12 is 48f41625a, 16 is 65ec06efb, 17 is 8a3fc1e2f, 18 is 702859f69,
  23 is 395a144e3, 24 is 01181954b), each with the update applied as
  `tools/regen.sh` does: `convert-ly --to=2.26.0` of LilyPond 2.26.0,
  the hand edits of the update (`tools/handedits.py`), and `nix fmt`.
  Applied to the parent of the update, this gives the files of the
  update byte for byte, so S24 is the update itself.
- head: the four files at d0a44cd2a, the state of 5b88f7bed.
- x11: S10 without the calls of Text that 02b04418f removes, except
  those before the `\cresc` of bar 18 and the `\dim` of bar 19.
- x13: S12 without the overrides that 13429f5ea removes, except the one
  before "smorz." in a4-PS-chopin-25-02-i.ly.
- x14: S13 without the call of Dynamik before the p of bar 45 of the
  wfp files.
- x25: S24 with the alternative fingerings of the i files in
  KlammerPaar and the calls of Text before them, as before the
  `\parenthesize` edit of the update.
- x26: S24 without the call of Dynamik before the chord of bar 68 that
  carries the pp, in all four files.

`tools/gen10.py` writes the variants and `tools/build9.py` builds the
series from 5e76624e4.  The distances of the commit messages come from
`ink.py` of mutopia/2026-12-23-review-1181 and `tools/touch.py`,
`tools/near.py`, and `tools/bar68.py`, which use it: minimum distances
between the glyph outlines of the embedded fonts and the vector paths
of the PDFs, where 0 points is contact.

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/51446260855>:
  the variants above; all 21 jobs succeed.  The PDFs and MIDI files of
  S10 to S17, x11, x13, and x14 are the same byte for byte as those of
  run 51388781177, which engraved the states of an interim series of 58
  commits, and the MIDI files of all variants are the same byte for
  byte, per file.  From S18 on, the PDFs of the wfp files differ from
  those of the interim states only in the "a tempo" of bar 58.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51446260938>:
  final build and strict check of d61bf8442, the series before its
  messages were changed, whose tree is that of d0a44cd2a; all jobs
  succeed.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51450201993>:
  cancelled; the bundle lacked its prerequisite cfc435f32.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51450551817>:
  final build of 5e76624e4 (old) and d0a44cd2a (new), both with tree
  c45435505, and strict check of f56a8b1f0, the merge of d0a44cd2a into
  strict-ci at f5149dc9d; all jobs succeed.  All 44 pieces engrave in
  both, `make check-pieces` and `make check-glyphs` pass, every file of
  the two builds is the same byte for byte, the notes of all 142 MIDI
  files are the same, and the status and warnings differ only in the
  paths of temporary directories.  The strict check exits 0 with empty
  `build/failed.txt` and `build/glyphs.txt`, and its warnings are those
  of run 51446260938.

The artifacts were copied into the branch
mutopia/2026-12-23-fix-1181-collect while `gh` could not download them.
