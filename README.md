<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject 1178 (unfold-repeats) at da3996558, head first, with layout variants

Review of MutopiaProject/MutopiaProject#1178, branch treewide/unfold-repeats,
restacked to da3996558 on #1220 at db7caf74b (same patch-ids as
250796c1d..c2acfd8f8).  Every job runs on ubuntu-latest, engraves one piece
with the build of the commit and LilyPond 2.26.0 of its flake, point-and-click
on, and measures ink contacts (no area threshold), gaps, pages, and MIDI notes
(`mutopia-review-1178b/measure.py`, `geom.py`).  `midipub.py` compares the
MIDI files with those of mutopiaproject.org.

| Run | ID | What |
|---|---|---|
| 1 | 51566112130 | the 46 pieces at da3996558; parents of the 7 layout commits; 2 pieces at db7caf74b; reproduction of fdec5247f |
| 2 | 51570252390 | 57 variants at da3996558 with one layout setting removed |
| 3 | 51570949037 | fingeringOrientations removed in 5 pieces; solace and maple variants |
| 4 | 51573021175 | fingeringOrientations removed in 22 more pieces; StaffGrouper basic-distance and system-system-spacing removed together |

Outcome:

- All 46 pieces engrave; 1306 ink contacts on A4 and letter at head after
  dropping bracket tips, multi-measure rests, tuplet bracket hooks, and voice
  follower lines; the description lists only 44 bar-line strike-throughs.
- The MIDI of the 44 `\unfoldRepeats` pieces has the pitch and onset of every
  published note; KV447 and KV495 differ as the description says.
- fdec5247f reproduces with convert-ly 2.26.0 and nix fmt apart from the two
  `'()` hand edits.
- Compressed pages: 95 pages of 16 pieces, as the description says.
  Removing StaffGrouper basic-distance and system-system-spacing together
  leaves none in diabeli.op149.1, diabeli.op149.2, and op149-4; removing
  `system-system-spacing.basic-distance = #15` of beethoven_rondo_op129 leaves
  3 of 11; one padding setting clears op149-17, op149-22, and op149-25.
- `\set fingeringOrientations` removed clears every fingering contact in each
  of the 27 pieces tested.  solace: `force-hshift` (partFour.ly:90,
  partFive.ly:135), `b16\rest` and `\stemDown` (partFour.ly:60-61),
  DynamicText extra-offset (partFour.ly:34), and `\tieDown` (partFive.ly:137)
  each cause contacts; maple: `\stemUp` causes 8, and its removal makes page 3
  over-full by 1.7 staff spaces.
