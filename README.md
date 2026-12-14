<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia: engrave the pieces whose scores the build does not find, with scores files and IPA fonts

Engraving with LilyPond 2.26.0 on `ubuntu-latest` of the pieces of the
`entries` list of the failure triage
(`mutopia/2026-12-14-failure-triage`), the six Japanese pieces, and the six
quartets of HaydnFJ/O76, with the tooling of
[yzhou216/MutopiaProject `entries-tooling`](https://github.com/yzhou216/MutopiaProject/compare/build-system...entries-tooling)
at 0ff49245b (five commits on `build-system` at eb85d8717) and the piece
commits of
[MutopiaProject/MutopiaProject#1183](https://github.com/MutopiaProject/MutopiaProject/pull/1183)
from `mutopia-entries/patches/`.

The workflow `.github/workflows/mutopia-entries.yml` has a job `sample`,
which engraves the 50 pieces of `mutopia-entries/sample.txt` with the old
and the new tooling and compares them with `compare.py`, and a job `engrave`
for each list, which applies the patches, engraves the list, runs
`make check-glyphs`, and summarizes the files, archive members, and PDF
fonts with `summarize.py`.  The last commit sets `sample` to `if: false` and
the matrix to `haydn` only, for run 3.

## Runs

- [49331877325](https://github.com/yzhou216/runner-sandbox/actions/runs/49331877325),
  tooling at 25e2a2680 (four commits, `scores` in the `-lys` directory):
  VivaldiA/O3/vivaldi-o3 failed on `../violinI.ily` and the like, which
  LilyPond 2.26 resolves from the including file; the Sceaux editions failed
  on their sources.
- [49392786220](https://github.com/yzhou216/runner-sandbox/actions/runs/49392786220),
  tooling at 0ff49245b:
  - `sample`: 48 of 50 pieces have the same files, archive members,
    metadata, and bytes.  HanonCL/virtuoso-pianist-pt1 and
    JapartJ/27-tmeiskin gain a preview and their header fields, which the
    old tooling took from a first score that writes only MIDI; their PDFs,
    MIDI, and sources are the same bytes.  The step fails on these two
    differences.
  - `engrave rest`: 12 of 12 engraved, `check-glyphs` passes, and the
    Japanese pieces use IPAMincho.
  - `engrave others`: the six Sceaux editions of the list and
    HandelGF/HWV56/Messiah, LullyJB/LWV61/LWV61Phaeton, and
    RoyerJNP/PremierLivre fail on their Sceaux libraries; SousaJP/JPSFotF on
    `override-auto-beam-setting`; MozartWA/KV525 and BachJS/BWV1080
    contrapunctusXVI and XVII engrave with the fixes of their lists.
  - `engrave haydn`: op76-n2 to op76-n6 engraved; op76-n1 failed on
    `\deprecatedcresc` in `1/iv-violoncello.ily`.
- [49394646690](https://github.com/yzhou216/runner-sandbox/actions/runs/49394646690),
  with the fix of op76-n1: `engrave haydn` engraved 6 of 6, and
  `check-glyphs` passes.

The names of the PDFs and MIDI files match the published archives on
mutopiaproject.org, with the PDFs in an archive named without `-a4`, except
the `Trombone.mid` of HandelGF/hallelujah, whose source the piece commits
remove, and `eine-kleine-nachtmusik-mvt1-4.pdf` of MozartWA/KV525, which
LilyPond 2.26 numbers after the four empty `\book` blocks of its parts.
