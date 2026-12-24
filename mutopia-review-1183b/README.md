<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject pull request 1183 at 7006bb9f9 with LilyPond 2.26.0, head first

Read-only review of `treewide/entries` (7006bb9f9 on `treewide/pitch`
1b772e632, master d3de81b29; not restacked).  All jobs ran on
`ubuntu-latest` with LilyPond 2.26.0 from the flake of each state, with
point-and-click on.  The workflow, measure.py, geom.py, compare.py and
crops come from mutopia/2026-12-24-review-1182c.  classify.py, cmp2.py,
compressed.sh and midicmp.py ran locally on the downloaded reports.

## Runs

- 51661488657 (commit 3ad1939, `states-1.json`): the 9 pieces at head, at
  the base and at the commits that change them, and strip variants of
  k130, hallelujah and op76-n1 to op76-n6 (patches in that commit);
  `nix fmt` at each commit, all clean.
- 51666169405 (`states.json`): the head again and one variant per kind of
  appearance code: k-bnp, k-ntb, k-mac, k-mdc, k-brk, k-stem; o-brk, o-bn,
  o-dir, o-tup, o-ts, o-rm for each quartet, o5-hp, o4-xo; v-strip.

## Outcome

- Head contacts match the description's totals after leaving out tuplet
  digits inside the staff (classify.py).
- Variants: removing `\override Score.BarNumber.padding = #3` (k130), the
  `\break` of violin1-i.ly:104 (k130), the page breaks, BarNumber
  overrides, stem and slur directions and Hairpin.minimum-length of
  op76 make listed head contacts go away (cmp2.py); the `\break` of
  timpani.ly:47 makes a compressed page of hallelujah go away.
- Compressed pages (gap under basic-distance, compressed.sh): k130 26,
  hallelujah 45, op76-n1 5, op76-n3 2, op76-n6 5, vivaldi-o3 400.
- vivaldi-o3: "Violone e Cembalo" starts at x = -10.3 pt.
- MIDI: every file has the published pitches and onsets.
