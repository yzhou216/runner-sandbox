<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of pull request 1183 (treewide/entries), engraved with the build of #1172 and LilyPond 2.26.0

Engraving on `ubuntu-latest` of the pieces of
[MutopiaProject/MutopiaProject#1183](https://github.com/MutopiaProject/MutopiaProject/pull/1183)
that engrave with it alone, with the build of #1172 (`build-system` at
8851d8244, `make check-pieces check-glyphs`).  The commits of the branch
come in as patches: `patches-new/` holds the five commits after the review,
9b35d7302 to 3619299a8 on master at 37e804ce2, and `patches-old/` the five
before it, b376e1687 to 0e40837db.

## Run

[49707728762](https://github.com/yzhou216/runner-sandbox/actions/runs/49707728762):

- `engrave new`: VivaldiA/O3/vivaldi-o3, MozartWA/KV130/k130,
  HandelGF/hallelujah, and HaydnFJ/O76/op76-n1 to op76-n6 engrave, and
  `check-glyphs` passes.  The names of their PDFs and MIDI files match the
  published archives, with the PDFs in an archive named without `-a4` and
  `-let`, except the `Trombone.mid` of HandelGF/hallelujah, whose source the
  branch removes.  MozartWA/KV525/eine-kleine-nachtmusik-mvt1 fails alone on
  `\deprecatedcresc` and engraves with the KV525 changes of a0334f842 of
  #1186, with the published names.
- `engrave old`: MozartWA/KV130/k130 before the review.  LilyPond ignores
  the four `<>\cresc` of the violins ("Ignoring non-music expression"),
  since `defs.ly` defines `cresc` as a markup.
- `compare`: the 44 MIDI files of k130 have the same notes in the two
  trees.  The A4 PDFs have no "cresc." text before the review and 4 in the
  score, 2 in the first violin part, and 2 in the second after it.
