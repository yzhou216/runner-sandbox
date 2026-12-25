# Review of MutopiaProject pull request 1182 at 86aa1bb09, head first

Fresh review of MutopiaProject/MutopiaProject#1182 (treewide/other-1), 86
commits f33528d69..86aa1bb09, under the rules of 2026-12-25 (direct causes
only; slurs, ties, and tuplet-bracket hooks on ledger lines count).
Scripts taken from mutopia/2026-12-25-review-1178d; `reproduce.sh` added.
All jobs on ubuntu-latest with LilyPond 2.26.0 of the flake of each commit,
point-and-click on.

## Runs

- Run 51709077443: the 13 pieces at 86aa1bb09, A4 and letter, with the
  MIDI files compared with those of mutopiaproject.org, and the
  reproduce job for e104ad8ce and 46571bdd5.  All engrave; reproduce
  passes but for the hand edits the messages list.
- Run 2: the heads of minuit_chretiens, BWV1041, Chop-28-17, Bach-Duet3,
  hwv361, quart18, and Coriolan with 41 variants of 86aa1bb09 (patches/),
  each removing one piece of appearance code to test whether it directly
  causes a contact or a compressed page.  `render.py` renders the pages
  of `pages.txt`; `midipub.py` now reads key signatures beyond 7 sharps
  and prints the most common duration ratios.

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->
