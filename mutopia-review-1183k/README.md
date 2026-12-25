# Review of MutopiaProject pull request 1183 at a3b6bcd64, commit by commit

Review of MutopiaProject/MutopiaProject#1183 (treewide/entries), 33
commits 1b772e632..a3b6bcd64, with weight on 0a6cf992b, 0ad5322bc,
7573bfe09, and dde78269d, under the rules of 2026-12-25.  Scripts after
mutopia/2026-12-25-review-1182f, with adaptive flattening (geomx.py) and
an exact measurement of one accidental against nearby curves (exact.py),
renders of its window with three renderers (render.py), a probe of the
ink right of the staves (probe.py), and the note head of each accidental
(owners.py).
All jobs on ubuntu-latest with LilyPond 2.26.0 of the flake of each
commit, point-and-click on; Python tools from nixpkgs 9166c1c57, the
revision of the project's flake.lock.

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/51785859871>
  (workflow mutopia review 1183k, d26a673): 39 states of k130 and
  op76-n1 to op76-n4 and op76-n6, at the parents of 0a6cf992b,
  0ad5322bc, 7573bfe09, and dde78269d, at these commits, at the first
  engraving commits and the head, and variants without `\italic`, with
  `-` for `^`, without the arco `^`, without the `!` of `es!` at op76-n3
  `iv-violin1.ily:39` (and with it restored at 7573bfe09), without the
  first `!` of op76-n1 `iv-violin1.ily:142`, without `\italic` of the
  cello "sempre stacc." of op76-n2, and without `\italic` of the "poco f"
  of op76-n6 `ii-violoncello.ily:49`; `nix fmt` at each of the 33 commits
  and `lint-commits`, both clean.  All jobs succeeded; op76-n2 fails at
  f5d0c82e4 (cannot find `iv-midi.ily` and the like), as expected.
  exact.py found no accidental here, since accidentals carry no links of
  their own.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51787752137>
  (mutopia review 1183k exact, 7153757): failed, the PDF artifacts hold
  `pdfs.tar`.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51788203602>
  (exact, 4d248cf): exact.py on the flat of `es!` at op76-n3
  `iv-violin1.ily:39`, at 02a68b289, at 02a68b289 without the `!`, and
  at 7573bfe09 with it restored; probe.py on page 2 of the letter
  `violoncello.pdf` of op76-n6.  The flat does not touch its slur:
  0.0037744 pt on page 12 of the A4 score (polygons at 1e-7 pt and
  Bezier distance agree), 0.0493, 0.0364, and 0.0375 pt in the A4 part
  and the letter score and part.  MuPDF's raster joins them on the A4
  score page; see the render run.  The overrun of 2.09 pt is the "f" of
  the "poco f" markup of `ii-violoncello.ily:49`, with and without
  `\italic`.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51788730396>
  and <https://github.com/yzhou216/runner-sandbox/actions/runs/51789377050>:
  failed, `grep` on an input file with only comments.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51789424420>
  (exact, 5697ce9): owners.py on 11 states; render.py on the four windows
  of the `es!` flat with MuPDF, pdftoppm, and Ghostscript.  pdftoppm
  shows a white gap of 0.0036 to 0.0041 pt on the A4 score page and
  matches the outlines within 0.0005 pt in all four; MuPDF draws the
  flat 0.0044 to 0.0066 pt larger than its outline, with and without
  antialiasing, and its slur within 0.0001 pt; Ghostscript leaves a
  larger gap.  No touching accidental at the head is written with `!`
  apart from op76-n6 `i-viola.ily:205` and `iv-violin1.ily:56`.

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->
