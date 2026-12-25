<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject #1183 review g: head engraving and ink contacts

Session branch of an independent review of
<https://github.com/MutopiaProject/MutopiaProject/pull/1183> at its head
b11a5b681, A4 and letter, with LilyPond 2.26.0 of the project's flake.

## How it works

- `.github/workflows/mutopia-review-1183g.yml` runs on a push that changes
  `review/states.json`.  Each state engraves one piece of the PR at a
  commit, optionally with a patch of `review/patches/`, first with the
  project's build (`build-aux/engrave-piece.sh`), then again with the SVG
  backend and `review/attrs.ily`, which tags the ink of every grob with its
  class and source location and writes the glyphs of text.
- `review/svgink.py` measures the ink of each SVG page with shapely:
  contacts (distance 0 or shared area) between grobs, the gaps between
  staves and systems, and ink past the paper.  `review/compare.py`
  compares the MIDI files and page counts with the published ones.
  `review/crops.py` and `review/words.py` crop and search the PDFs of the
  build.
- `.github/workflows/mutopia-review-1183g-pdf.yml` runs on a push that
  changes `review/pdf.txt` and measures the gaps between staves and systems
  in the PDFs of the build at the head (`review/pdfgaps.py`).

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/51714480362>:
  head, first version; text was not measured.  Cancelled by the next run
  after hallelujah and op76-n1 finished.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51716266834>:
  head; the glyphs of text were not written (translated stencils).
  Cancelled by the next run.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51717671206>:
  all nine pieces at the head, and the variants k130-nobeam (no manual
  beam on the triplet of `flute2-ii.ly:28`) and n1-nostaffsize (no
  `set-global-staff-size` in the op76-n1 score).
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51723388542>:
  variants n5-nobeam, hal-nostemdown, hal-autobeam, k130-nobeam2, and
  k130-code and n1-code to n6-code (no `!` on the notes whose accidental
  touches, no `\italic` or `^` on the texts that touch bar lines); plain
  SVG engravings of k130 and vivaldi-o3 without `attrs.ily`; crops and
  word boxes of the PDFs at the head.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51724054838>:
  gaps between staves and systems in the PDFs of the head.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51731178019>:
  ink more than 0.5 pt right of the staves and ink past the paper in the
  PDFs of the head (`review/pdfink.py`).

## Results

- The SVG backend lays out text wider than the PDF backend, also without
  `attrs.ily` (the plain variants), so text contacts, the gaps of pages
  with text, and page numbers from the SVGs can differ from the PDFs.
  The PDF measurements are the reference: the compressed pages of
  `pdfgaps.py` match the PR description for all nine pieces, and no text
  contact checked in a PDF crop was real.
- Direct causes found at the head: the manual beams across the bar line
  at `op76-n5-lys/i-viola.ily:74` and `i-violin2.ily:84` (12 contacts),
  `\autoBeamOff` at `hallelujah-lys/bass.ly:10` (48 flags on ledger
  lines), `\stemDown` at `hallelujah-lys/trumpet2.ly:11` (4 flags on note
  heads), and the manual beams of flute 2 in the second movement of k130
  ("already have a beam").  The variants remove each without adding a
  contact.
- The notes written with `!` cause 223 accidental contacts; removing the
  `!` clears them.
- Lyric hyphens at the ends of hallelujah systems end up to 3.34 pt right
  of the staves on 9 pages.  vivaldi-o3 has ink left of the paper on 19 A4
  and 20 letter pages ("Violone e Cembalo").
