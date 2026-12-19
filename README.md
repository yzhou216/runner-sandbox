<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of pull request 1180 (treewide/other-2) at d59b04b4c, engraving of the head and of each commit's state, collision scans, and variants of Traviata_13 and Fantasia with LilyPond 2.26.0

Session for <https://github.com/MutopiaProject/MutopiaProject/pull/1180>
at d59b04b4c33c29d0e86c2fe87121b12a113ca62f.  Every job runs on
ubuntu-latest (x86_64-linux) with LilyPond 2.26.0 and the tooling of
collection-pages (MutopiaProject/MutopiaProject#1176) at df3e94724.
`compare.sh`, `compare-bytes.sh`, `midi-notes.py`, `left-out.txt`,
`pieces.txt`, and `tools/` come from `mutopia-fix-1180` of the session
branch `mutopia/2026-12-17-fix-1180` at eda2fba2b.

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/50479802793>,
  `.github/workflows/mutopia-review-1180f.yml` at 4cd0a4d76, succeeded.
  The head job engraves the 13 piece directories of d59b04b4c: 12
  engrave, the warnings and pages match the pull request, every file of
  dist/ftp is byte for byte the same as in the engrave-final artifact of
  run 50451027411 (60 of 60), and the MIDI notes of 8 of the 12 pieces
  match the published MIDI.  The states jobs (hwv, hor56, fan, pict,
  rach, erl, trav, tit, veni) engrave each piece at each commit that
  changes it, with `mutopia-review-1180f/states.sh`, and scan each state
  for collisions.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/50482379083>,
  `.github/workflows/mutopia-review-1180f-variants.yml` at ee2ee3aca,
  succeeded.  States `p-NAME` apply `mutopia-review-1180f/patches/NAME.diff`
  to d59b04b4c.
  - trav-vel, without `\once\override TextScript.padding = #-1` before
    "Velocissimo." of bar 295 of Traviata_13: the PDF, MIDI, and preview
    files are byte for byte the same as those of d59b04b4c.
  - trav-tsp, without the two `\override TextSpanner.padding = #2`: the
    spanner texts move by 0.5 to 2 points, and the 9 hits of bar lines
    on text on page 12 of both paper sizes stay.
  - fan-smorz, with `s2.-"smorzando"` for `s-"smorzando"` in line 42 of
    secondo3.ly of Fantasia, as in line 151 of primo3.ly: the tempo track
    of Fantasia.mid ends at quarter note 544, with the notes, against 559
    at d59b04b4c, and the notes are the same.  The letter score has 15
    pages against 17, and its page 8 is compressed (5.61 staff spaces
    between systems against 8); the A4 score keeps 16 pages, with pages
    9, 11, and 12 compressed.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/50482379024>,
  `.github/workflows/mutopia-review-1180f.yml` at ee2ee3aca, started by
  the push of the variants and cancelled.
