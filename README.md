<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject #1189 review, group e: head variants of Debussy L117, HallRB, Rachmaninoff Op. 23 Nos. 1, 4, 6, and Reger Op. 42

Variants of the head da32ec27d of treewide/guile, each a patch in
mutopia-review-1189b-e/variants/ that removes one kind of appearance
code, engraved with the build of the head and LilyPond 2.26.0, A4 and
letter, in the C locale, by the workflow mutopia-review-1189b-e-var.yml
(a copy of the variants workflow of mutopia/2026-12-24-review-1189b).
The parents are the head states of the main run 51565479945 on that
branch.

Runs:

- 51572052773: cancelled; the patch paths were wrong.
- 51574808957: the 25 variants of variants.json except rg-tr63.
- 51577583579: rg-tr63 only (ONLY filter).

hall-diag and hall-ragged also patch build-aux/engrave-piece.sh to write
the score and paper before each LilyPond run into the log.
