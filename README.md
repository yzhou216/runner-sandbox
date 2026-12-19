<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: seventh review of pull request 1180 (treewide/other-2) at fd7a4df7d, engraved with LilyPond 2.26.0 and the current collection-pages tooling, with the states of every commit, skip durations, and MIDI track ends

Session for <https://github.com/MutopiaProject/MutopiaProject/pull/1180>
at fd7a4df7dba56c68a980c26a6acc164ae526cc41 (36 commits on 37e804ce2).
Every job runs on ubuntu-latest (x86_64-linux) with LilyPond 2.26.0 and
the tooling of collection-pages (MutopiaProject/MutopiaProject#1176) at
41b7e30a67b6d2303ba777662c1ea3087c1025d8, its head since
2026-12-19T17:13:45Z.  `compare.sh`, `compare-bytes.sh`,
`midi-notes.py`, `left-out.txt`, `pieces.txt`, `states.sh`, and `tools/`
come from `mutopia-fix-1180f` of `mutopia/2026-12-19-fix-1180f`;
`durations.sh`, `tools/review-durations.ily`, and
`patches/fan-pianostaff.diff` are new.

## Run

<https://github.com/yzhou216/runner-sandbox/actions/runs/50539482340>,
`.github/workflows/mutopia-review-1180g.yml` at 259e60e, succeeded.

- head: the 13 piece directories of fd7a4df7d; 12 engrave, and
  HaydnFJ/O76/op76-n1 fails as expected.  `check-glyphs` passes.  All 60
  files of dist/ftp are byte for byte the same as in the final-head
  artifact of run 50510773111 (tooling 431c2f253), and so are the
  warnings, the scans, the gap measurements, and the judgements of
  compressed pages.  The MIDI notes of 8 of the 12 pieces match the
  published MIDI.
- durations: `tools/review-durations.ily`, included with
  `-dinclude-settings`, reports the end of the notes and rests, the end
  of the spacers, and the last time step of each score.  Only
  Erlkoenig_alt runs past its music: `meloNotePart` ends with
  `\pageBreak \skip 1*3`, so the score ends at whole note 151 against
  148, and page 7 of both paper sizes holds only the empty bars 149 to
  151 of the voice staff.  The published A4 PDF of
  Mutopia-2009/01/11-1621 (LilyPond 2.12.1) has the same page.
- MIDI track ends: the tempo track of every MIDI file ends at the end of
  the music; Fantasia.mid at quarter note 544, its last note at 543.
- states: each commit of the branch, engraved alone, for HWV370,
  horetzky3, horetzky56, Fantasia (and fd7a4df7d with the PianoStaff
  definition put back, which gives the same PDF and MIDI files),
  magicflute-17-aria, pictures-at-an-exhibition, rach-prelude23-05,
  Erlkoenig_alt, claro-de-luna, Titelouze-Conditor, Veni_Creator, and
  Traviata_13.  Each removal of appearance code removes the collision
  that its commit names, and no state changes a MIDI file except where
  the description says so.

Run 50076881715 of `mutopia/2026-12-17-fix-1180` was checked too: each
of the variants hwv-pb-p2, hwv-pb-p3, hwv-pb-p4, and hwv-pb-v3 adds one
`\pageBreak` and aborts on the assertion of page-breaking.cc:1125.
