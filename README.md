<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: final run of pull request 1180 (treewide/other-2) at fd7a4df7d after the sixth review, with the states of the rewritten commits, Fantasia and Traviata_13 variants, and collision scans with LilyPond 2.26.0

Session for <https://github.com/MutopiaProject/MutopiaProject/pull/1180>
at fd7a4df7dba56c68a980c26a6acc164ae526cc41, which fixes the findings
recorded on `mutopia/2026-12-19-review-1180f` (runs 50479802793 and
50482379083).  Every job runs on ubuntu-latest (x86_64-linux) with
LilyPond 2.26.0 and the tooling of collection-pages
(MutopiaProject/MutopiaProject#1176) at 431c2f253, its head when the run
started.  `compare.sh`, `compare-bytes.sh`, `midi-notes.py`,
`left-out.txt`, `pieces.txt`, `states.sh`, the patches `trav-vel.diff`
and `trav-tsp.diff`, and `tools/` (but `midi-end.py`) come from
`mutopia-review-1180f` of that branch; `tools/sites.py`, `tools/defs.py`,
and `tools/barlog.ily` from `mutopia-fix-1180` of
`mutopia/2026-12-17-fix-1180` at eda2fba2b.

## Run

<https://github.com/yzhou216/runner-sandbox/actions/runs/50510773111>,
`.github/workflows/mutopia-fix-1180f.yml` at f0fead7, succeeded.

- head: the 13 piece directories of fd7a4df7d; 12 engrave, and
  HaydnFJ/O76/op76-n1 fails as expected.  `check-glyphs` passes.  56 of
  the 60 files of dist/ftp are byte for byte the same as in the
  review-head artifact of run 50479802793 (d59b04b4c); the other four are
  Fantasia-a4.pdf, Fantasia-let.pdf, Fantasia.mid, and Fantasia-lys.zip.
  Fantasia.mid has the same 3397 notes, and its tempo track ends at
  quarter note 544 with the notes, against 559 before.  The warnings are
  the same as in run 50479802793.  The scans and the gap measurements
  differ only for the two PDF files of Fantasia: the letter score has 15
  pages against 17, page 8 of the letter score is compressed (5.61 staff
  spaces between systems against 8), and pages 9, 11, and 12 of the A4
  score stay compressed.  The MIDI notes of 8 of the 12 pieces match the
  published MIDI, as before.
- states fan (acda4d4e7, 0f1a659d4, 7852356fb): the PDF, MIDI, and
  preview files of 0f1a659d4 are byte for byte the same as those of
  acda4d4e7.  With the context definitions (0f1a659d4), LilyPond warns
  that it compresses pages 3, 9, and 13 of the A4 score (17 pages) and 9
  of the 16 pages of the letter score (3, 4, 7, 8, 9, 10, 13, 14, and
  15), and all 17 A4 pages and letter pages 2 to 16 have systems closer
  than the default distance.  Without them (7852356fb), the A4 score has
  16 pages and the letter score 15, with no such warning.  Every state
  has the tempo track of Fantasia.mid end at 544.
- states fan-var (fd7a4df7d, p-fan-e1, fd7a4df7d, p-fan-e2): without the
  first `\break` of Fantasia.ly, pages 5, 8, 10, and 11 of the A4 score
  are compressed, against 9, 11, and 12; without the second, the A4
  score is the same and page 8 of the letter score stays compressed.
- states erl (25b32e5f7, 4c1a7bc39): the update with the folded
  crescendos and decrescendos engraves without warnings; the MIDI file
  and the preview are the same as before it.
- states trav (a8e1bdc7f, 58d4218c6, f5a325e0e, fd7a4df7d): 58d4218c6
  removes the two hits of the p of bar 21 on the bar line of page 2 of
  the A4 score and adds none; f5a325e0e removes the four hits of the
  fingerings 1 and 3 of bar 21 on note heads on page 2 of both paper
  sizes and adds none.  The MIDI file is the same in every state.
- states trav-var (fd7a4df7d, p-trav-vel, fd7a4df7d, p-trav-tsp): without
  `\once\override TextScript.padding = #-1` before "Velocissimo." the
  PDF, MIDI, and preview files are byte for byte the same; without the
  two `\override TextSpanner.padding = #2`, the 9 hits of bar lines on
  text on page 12 of both paper sizes stay.

## Local builds of Fantasia

`local-fantasia.sh` builds Fantasia at a commit of the project with
point-and-click links and the bar log, with the LilyPond 2.26.0 of the
devshell of the project, and groups the scan hits into sites.  Its scans
are the same as those of the PDF files of the runs: d59b04b4c as in run
50479802793, fd7a4df7d as in run 50510773111.  `collisions/` has the
scans and the sites of both.  At fd7a4df7d, Fantasia has 31 sites
against 25: the "cresc." of bar 142 on the cross-staff beam (A4 page 16,
also on a stem, and letter page 14), the note head on the tie in bars 31
and 32 of the letter score, and accidentals touching a slur, 13 in the
A4 score and 15 in the letter score, against 11 and 11.  The new ones
are in bars 147 and 152 of both scores and in bars 92, 144 (a second),
and 145 of the letter score; the one of bar 123 of the letter score is
gone.  No site has appearance code of the piece at it.
