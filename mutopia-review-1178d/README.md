# Review of MutopiaProject pull request 1178 at 1ab4e4663, head first

Fresh review of MutopiaProject/MutopiaProject#1178 (treewide/unfold-repeats),
62 commits f060ae2df..1ab4e4663, under the rules of 2026-12-25 (direct
causes only; slurs, ties, and tuplet-bracket hooks on ledger lines count).
Scripts taken from mutopia/2026-12-24-review-1220e; `midipub.py` added.
All jobs on ubuntu-latest with LilyPond 2.26.0 of the flake of each commit,
point-and-click on.

## Runs

- 51702318511: 113 states, each of the 46 pieces at each commit that
  touches it (heads included), A4 and letter; MIDI of each head against
  the files that mutopiaproject.org publishes; convert-ly 2.26.0 and nix
  fmt reproduction of 14dd8e385.  All jobs succeeded; only
  op149-6@83a58b2aa fails to engrave, as expected.
- 51706394059: 15 variants on the head: KV447 horn.ily 253 and 255 without
  the written slur of the appoggiaturas (`kv447-appo`), solace partTwo.ly
  26 and 36 without `\stemNeutral` and `\stemUp` (`solace-stem`), and the
  DynamicText and Hairpin extra-offset overrides of the Dynamics context of
  O163 s1-2, s1-4, s2-1, s2-3 removed together and one at a time.  All
  jobs succeeded.

## Outcome

- Compressed pages at head: 49, as the description lists.  Warnings: only
  the cyclic-dependency programming error of beethoven_rondo_op129.  No ink
  past the paper edge.
- Contacts at head (distance 0 or shared area): 845, plus 39 tuplet-bracket
  hooks on ledger lines.  The description's table counts about 26 near
  misses (distance 0.006 to 0.047 pt) as contacts.
- `kv447-appo` ends all 12 slur-on-slur contacts of horn.ily 253 and 255
  and adds none; MIDI unchanged.
- `solace-stem` leaves the two hooks; the O163 extra-offset variants change
  no page.
- 14dd8e385: convert-ly leaves `(unfold-repeats mus)`; the `'()` argument
  is a hand edit.

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->
