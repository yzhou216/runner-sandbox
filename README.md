<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject pull request 1180 at fba7dfce3 with LilyPond 2.26.0, commit by commit

Engraves the base and every commit of each of the 12 pieces of
<https://github.com/MutopiaProject/MutopiaProject/pull/1180> (range
515a2f7a3..fba7dfce3) and the variants that the commit messages cite,
with LilyPond 2.26.0 and the build of each commit, A4 and letter, on
ubuntu-latest runners, and measures warnings, pages, gaps, MIDI notes, and
ink contacts with the source of each object and of the nearest note head.

geom.py, measure.py, compare.py, crops.py, crops-all.sh, wrap.sh,
reproduce.sh, and fmtcheck.sh come from mutopia/2026-12-24-review-1182c;
measure.py also writes the source of the note head nearest to each
contact (column nh).

## Runs
Contacts are compared by the file, the two classes, and the source of
the nearest note head, with the line numbers of the parent mapped through
the difference of the sources; only distance 0 or shared area counts.

## Runs

- 51647072627 <https://github.com/yzhou216/runner-sandbox/actions/runs/51647072627>:
  states-1.json, 82 states (base and every commit of the 12 pieces, and
  the variants v-hwv-k26, v-hwv-k38, v-hwv-k14, v-hor56-vp, v-hor56-vc,
  v-ivc-pc, v-ivc-c, v-gg-rev), the reproduce job (convert-ly and nix fmt
  on the parents of b22e87ad1, 00d5fe2c1, a0798b02e, fba7dfce3), and
  fmtcheck.  Success.
- 51662121078 <https://github.com/yzhou216/runner-sandbox/actions/runs/51662121078>:
  states.json, variants of the head (v-gg-rev4, v-gg-rev5, v-gg-tiedown,
  v-gg-tsdown, v-ivc-allshift, v-rach-up, v-rach-slurup).  Success.

## Outcome

Every commit message checks out against its own commit and parent, and
every update commit reproduces.  The b8b4081f9 counts (9 and 13 removed,
3 and 3 added; 44 and 12 at the head) reproduce exactly.  Slurs and ties
on ledger lines, which this geom.py counts and the pull request treats as
contacts by design, are in none of its lists: 334 at the head of
pictures-at-an-exhibition, 11 in rach-prelude23-05, 14 in claro-de-luna,
and 9 in Traviata_13, some caused by kept appearance code (v-rach-slurup,
v-rach-up, v-gg-tiedown).
