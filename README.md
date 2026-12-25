<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject pull request 1220 at 7970bea09, head in depth

Fresh review of MutopiaProject/MutopiaProject#1220 (remaining-failures),
16 commits f73fd8005..7970bea09, under the rules of 2026-12-25.  The
four engraved pieces at the head (KV594 with the Fantasia commits of
#1180 at 12f6a11c2, REMIX_AE_I with the commit of #1185 at 6eb23632f),
and the five header-only pieces at master, parent, and head.  Scripts in
`r1220g/`; `geom2.py` and `measure2.py` follow geom.py and measure.py of
mutopia/2026-12-25-review-1182f with a fine stage (curves flattened to
1e-6 pt) and a second measure on the curves for near misses.  All jobs
on ubuntu-latest with LilyPond 2.26.0 of the flake of each commit,
point-and-click on.

## Runs

- 51833723786
  (<https://github.com/yzhou216/runner-sandbox/actions/runs/51833723786>):
  the heads of rialto_ripples, autumn, KV594 (with #1180), and
  REMIX_AE_I (with #1185), KV594 and REMIX_AE_I also at the parents of
  their #1220 commits, and the five header-only pieces at master, parent,
  and head.  All jobs passed.  Header-only pieces: pages of master and
  parent render the same, the head changes only the tagline or footer
  page, MIDI files byte for byte the same.
- 51836880024
  (<https://github.com/yzhou216/runner-sandbox/actions/runs/51836880024>):
  the four heads again, with slanted single strokes classed as `diag`
  and multi-measure rest bars as `mmrest`, and removal variants:
  rialto line 43 beams (v43, v43t), `interscoreline` (visl); autumn
  tuplet beams of movement 1 (vt1) and movement 3 (vt3), and the beams
  at autumn1.ly:142, autumn3.ly:127 and :249 (vb); REMIX_AE_I padding
  (vpad), `ragged-bottom` (vrb), `ragged-last-bottom` (vrlb),
  `breakbefore` (vbb), the beam across the bar line at line 227
  (vbeam); KV594 `\break` at Fantasia.ly:19 (vbr19), :22 (vbr22), and
  both (vbr).  All jobs passed.
- 51840278331
  (<https://github.com/yzhou216/runner-sandbox/actions/runs/51840278331>):
  REMIX_AE_I without `#(set-default-paper-size "a4")` (vps), and that
  with `ragged-last-bottom`, the padding, and `ragged-bottom` removed in
  combinations.

## Outcomes

- rialto_ripples: no warning; compressed pages and over-full systems as
  the description gives them.  Contacts as listed in the description,
  plus the number 3 of bar 1 of guitar 1 (`rialto_ripples-music.ly:43`),
  which crosses the bottom staff line in the guitar 1 part and the score
  on both papers (4).  Without the beams of line 43 it still touches and
  a bracket hook crosses the line too; without the triplet's beam alone
  the pages render the same.  `interscoreline` has no effect.
- autumn: no warning; compressed pages and the two overruns as
  described.  36 numbers 3 per file (score and solo part, both papers)
  touch an outer staff line: 20 with the centre outside the staff, 16
  crossing the line from inside; 2 more touch only inner lines.  The
  manual beams of the tuplet blocks do not clear them (movement 1), or
  clear some while the notes move by up to 7.01 pt and the letter score
  breaks differently (movement 3).  The beams at autumn1.ly:142,
  autumn3.ly:127 and :249 clear nothing.  No ink reaches more than
  0.25 pt past the staff ends apart from the two overruns and the
  tagline box.
- KV594 with #1180: 12 warnings (already have slur, 5 places; beam
  slope, primo3.ly:36), compressed A4 pages 9, 11, 12 and letter page 8,
  7 systems whose `cresc.` dashes end 0.25 pt past the staff ink, 53
  contacts.  The two `\break`s do not end a system on a compressed page;
  alone neither lowers a count.
- REMIX_AE_I with #1185: 6 bar check warnings, compressed pages 1, 3,
  4, 5, 6 on both papers, 4 contacts of the beam `b8[ | a]` of line 227
  with its bar line (removing the beam clears them).
  `#(set-default-paper-size "a4")` makes the letter file A4; without it
  the letter file is letter with 5 compressed pages, and then without
  the padding 3.  `ragged-last-bottom=##f` lowers the letter count only
  while the letter file is A4.  `ragged-bottom=##f` and `breakbefore`
  have no effect.
