<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject pull request 1182 at ee4fb965e with LilyPond 2.26.0, head first

Engraves every state of the 14 pieces of
<https://github.com/MutopiaProject/MutopiaProject/pull/1182> (range
e5db2bfbf..ee4fb965e) and variants of the head with LilyPond 2.26.0 and
build-aux/engrave-piece.sh, in A4 and Letter, on ubuntu-latest (amd64)
GitHub-hosted runners.  Each job reports the warnings, the MIDI note
events, the pages, the staff distances, and the ink contacts with their
source locations (point-and-click).

geom.py, measure.py, compare.py, crops.py, crops-all.sh, wrap.sh,
reproduce.sh, and fmtcheck.sh come from mutopia/2026-12-24-review-1220;
measure.py also writes the source text at the column of each object.

## Runs

- 51566026817 <https://github.com/yzhou216/runner-sandbox/actions/runs/51566026817>:
  states.json, 71 states (every commit of minuit_chretiens, BWV1041,
  Bach-Duet3, Chop-28-17, ArtDeToucherLeClavecin, and hwv361; base and
  head of the others; Sym9 head only), the reproduce job (convert-ly
  and nix fmt on the parents of 4faa60191 and f987d4bc7), and fmtcheck
  (nix fmt at each commit).  Success.
- 51567778731 <https://github.com/yzhou216/runner-sandbox/actions/runs/51567778731>:
  variants of minuit_chretiens, BWV1041, and Chop-28-17 (states-v1.json).
  Success.
- 51568642449 <https://github.com/yzhou216/runner-sandbox/actions/runs/51568642449>:
  variants of ArtDeToucherLeClavecin and min-f16 (states-v2.json).
  Success.
- 51570345574 <https://github.com/yzhou216/runner-sandbox/actions/runs/51570345574>:
  quart18, hwv361, and Sym9 without manual breaks, and don-sd218
  (states-v3.json).  Success.
- 51572101959 <https://github.com/yzhou216/runner-sandbox/actions/runs/51572101959>:
  Sym9 without two PhrasingSlur and five script-priority overrides
  (states-v4.json).  Success.
- 51572632037 <https://github.com/yzhou216/runner-sandbox/actions/runs/51572632037>:
  Sym9 without the breaks of the third or the fourth movement
  (states-v.json).  Success.

## Outcome

Every base state fails, as the pull request says; the reproduce and
fmtcheck jobs pass.  The head counts of the pull request description
are reproduced, except that it leaves out tuplet numbers sitting on an
outer staff line from outside.  The variants show code of the pieces
that causes contacts at the head and that the pull request keeps; see
the review report.
