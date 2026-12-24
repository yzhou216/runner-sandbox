# Mutopia Project: fresh review of pull request 1180 (treewide/other-2) at 9cfe55a19, head first, every piece and commit engraved with LilyPond 2.26.0

Pull request: <https://github.com/MutopiaProject/MutopiaProject/pull/1180>,
head 9cfe55a19e0b148f4e5f010bd9fe5735f42e328b, on treewide/unfold-repeats
at 515a2f7a355b4951dea602e654bccf82e32a3d27 (the restack of ee15466cd on
da3996558, same patches).

Scripts in `mutopia-review-1180-head/`, taken from
`mutopia/2026-12-24-review-1180`.

## Runs

- 51614663629: base, every commit and the head of the 12 pieces, A4 and
  letter, plus the reproduce job (convert-ly and `nix fmt` from each
  update commit's parent).  All jobs succeeded.
- 51619305930: variants at the head: v-gg-su-all, v-gg-su-a, v-gg-su-b
  (Great Gate grace `\stemUp`), v-trav85, v-fansec20, v-fanpri118.
- 51620992967: v-r591, v-r613, v-r615, v-r619 (rach-prelude23-05
  `\shape` lines) and v-gg-su-6ee (Great Gate grace `\stemUp` at
  6ee223cce).

## Outcome

- Great Gate of Kiev: the grace `\stemUp` in `\\` second voices
  (great-gate-allegro.ily lines 87, 99, 110, 298, 316 at the head) puts
  flags and grace slashes on ledger lines.  Removing them takes away 8 A4
  and 12 letter flag-ledger contacts at the head and adds 1 slur-on-flag
  per size; at 6ee223cce it takes away 9 A4 and 13 letter and adds 3
  slur-on-flag per size.  MIDI unchanged.
- rach-prelude23-05 `\shape` lines 591, 613, 615, 619: removing them
  changes no contact.
- v-trav85, v-fansec20, v-fanpri118: no contact removed.
- Every other count, gap and page claim in the description matched.

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->
