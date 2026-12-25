<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject pull request 1183 at 2652f3f90, the head in depth

Scripts geom.py, measure.py, links.py, and midipub.py taken from
mutopia/2026-12-25-review-1182f.  All jobs on ubuntu-latest with LilyPond
2.26.0 of the flake of each commit, point-and-click on, PyMuPDF from the
nixpkgs revision of the flake.lock of the reviewed commit.

## Runs

- 51850082798: engrave and coarse measure, the nine pieces at the head
  and hallelujah at the parent without Trombone.ly (states.json); all ok.
- 51852157480: analyze, fine contact methods, overruns, MIDI; k130 failed
  in midi.py on a 10-sharp key (fixed later), the rest ok.
- 51852696701: analyze again with method B taking the stroke of slurs and
  ties; ok.
- 51853219240: analyze with exact staff spaces for gaps and the
  whole-concerto MIDI names of vivaldi-o3; ok.
- 51852847408: font, direction, and "!" variants at the head
  (states2.json); all ok.
- 51854259478: break and staff-size variants at the head (states3.json);
  all ok.  n3-b3 (no Var. III break of II) lowers the compressed pages of
  the letter score.pdf of op76-n3 from 2 (8, 10) to 1 (8).
- 51854662113: flag and note head contacts (flaghead.py); flaghead.tsv
  written for every piece, the job then failed in the summary step, which
  expects overrun.tsv.
- 51856933534: n3-b3 plus each other break group of op76-n3 II
  (states4.json); all ok.  None lowers the count further: b3b1 moves page 8
  to 9, b3b2 and b3b4 leave page 8.
