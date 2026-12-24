# Mutopia Project: fresh review of pull request 1178 (treewide/unfold-repeats) at c2acfd8f8, every commit and its parent engraved with LilyPond 2.26.0, ink contacts from the vector geometry of the PDFs

Pull request: <https://github.com/MutopiaProject/MutopiaProject/pull/1178>,
head c2acfd8f88ed448bcd3ef4756d13db1bed128005, on remaining-failures at
250796c1dda3ff75822683843c69a4cc5ff4e50d.

Runner: ubuntu-latest, LilyPond 2.26.0 from the flake of each state.

`mutopia-review-1178x/` holds the scripts, with `measure.py`, `geom.py`,
`compare.py`, `crops.py`, and `links.py` from
`mutopia/2026-12-24-review-1180`, and `compare-midi.sh` and
`midi-notes.py` from `mutopia/2026-12-16-review-1178`.  `gen.py` writes
`states.json` and the variant patches of `variants/`.

## Runs

- Run 1, <https://github.com/yzhou216/runner-sandbox/actions/runs/51530507163>
  (03438bc): 190 states of `states.json`, every commit of the pull
  request, its parent, and single-setting variants.  Success.
- Run 2, <https://github.com/yzhou216/runner-sandbox/actions/runs/51534957452>
  (9702788): 92 states of `states2.json`, combined removals, variants
  without `fingeringOrientations`, and point-and-click head states.  The
  compare job fails by design, as it finds no parent states of run 1.

`gapcheck2.py`, `triage.py`, `nofo.py`, and `linkmap.py` ran locally on
the downloaded reports.

## Outcome

Not ready.  The pull request was restacked during the review to
da3996558 on db7caf74b with the same patches and messages; no file of
the 46 pieces changed.

- Compressed pages that the pieces' own spacing settings cause stay:
  removing the StaffGrouper `basic-distance` and `system-system-spacing`
  together clears every compressed page of diabeli.op149.1,
  diabeli.op149.2, and op149-4; `basic-distance` with StaffGrouper
  `padding` clears op149-23; StaffGrouper `padding` or
  `markup-system-spacing` alone clears op149-17 and op149-22; `padding`
  clears op149-25; the `\paper` block of op129 clears its 11.
  KV447 and KV495 stay compressed without every tested setting.
- About 700 ink contacts at the head are not in the description,
  among them accidentals on slurs and ties, dynamics struck by bar
  lines, and fingerings on accidentals.  Without `fingeringOrientations`
  the fingering contacts of op149-6, -16, -17, -19, -23, -24, -25, and
  diabeli.op163.s1-4 go away.
- The description counts 49 pieces and says #1149 fixes
  JoplinS/sugar-cane; master has 48 pieces that call `unfold-repeats`,
  and sugar-cane already uses `\unfoldRepeats` on master.

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->
