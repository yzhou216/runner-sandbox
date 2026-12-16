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

## Variants of vivaldi-o3

[49754686779](https://github.com/yzhou216/runner-sandbox/actions/runs/49754686779),
from `.github/workflows/mutopia-review-1183-vivaldi.yml`, engraves
VivaldiA/O3/vivaldi-o3 with the commits of `patches-new/` and the patches
of `mutopia-review-1183-vivaldi/`: `base` without a patch,
`time-signature` without `\override Score.TimeSignature.stencil = ##f` at
`2/notes3.ily:5`, `text-directions` with `-"..."` in place of the 276
`_"..."` texts, and `both`.  A `lilypond` wrapper writes its arguments to
the log of the piece before each run.

- In all four, the warnings "compressing over-full page by 1.7
  staff-spaces" and "page 34 has been compressed" come from the letter run
  of `1/score.ly`, and no other warning remains.  Neither change clears the
  compressed page.
- `compare`: the 180 MIDI files of each variant have the same notes as
  `base`, and each score has the same number of pages.
- The staff gaps of the PDFs of 49707728762, measured with pymupdf, agree:
  page 34 of the letter `1/score.pdf` has gaps of 19.4 pt, below the
  smallest gap of every other page of that score (22.0 pt), while page 34
  of the other ten scores of 34 pages or more has none below its other
  pages.

## Variants of vivaldi-o3 and k130

[49867162740](https://github.com/yzhou216/runner-sandbox/actions/runs/49867162740),
from `.github/workflows/mutopia-review-1183-variants.yml`, engraves
VivaldiA/O3/vivaldi-o3 and MozartWA/KV130/k130 with the commits of
`patches-new/`, each as it is (`base`) and with one patch of
`mutopia-review-1183-variants/`.  The `time-signature` variant of
49754686779 changes `2/notes3.ily`, which `1/score.ly` does not include.

- vivaldi-o3 `tuplet-span`, without the eight `\tupletSpan 4` of
  `1/notes3.ily`: the letter `1/score.ly` compresses page 34 by 2.3
  staff-spaces, where `base` compresses it by 1.7, and page 40 by 4.5,
  and the A4 `1/score.ly` compresses page 28 by 0.6.  The smallest staff
  gaps, measured with pymupdf, are 19.22 pt on page 34 of the letter
  score (19.39 pt in `base`), 18.53 pt on its page 40 (22.55 pt), and
  19.74 pt on page 28 of the A4 score (25.06 pt).  The 180 MIDI files
  have the same notes as `base`, and every PDF has the same page count.
- k130 `beams`, without the manual beams of
  `\tuplet 3/2 { g16[( bes d)] }` at `flute1-ii.ly:26` and
  `flute2-ii.ly:28`, which `\partcombine` combines at
  `k130-score.ly:133`: "already have a beam" moves from
  `flute2-ii.ly:28:31` to `:28:45`, the `[` of `f,8[ e]`, and "already
  have slur" from `:28:32` to `:28:31`.  The 44 MIDI files have the same
  notes as `base`.
- In `base`, page 34 of the letter `1/score.pdf` of vivaldi-o3 has 15
  staff gaps: four of 19.39 pt and the others 20.82 to 33.25 pt.  The
  smallest gap on any other page is 22.03 pt, on page 35.
