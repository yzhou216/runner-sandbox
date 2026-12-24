<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Fix round 1186, group small: Chopin Op. 9 No. 2 overrides, Kopprasch page breaking, van Duyse crescendos, Elias dim., Ippolitov-Ivanov hairpins, Dandrieu force-hshift

Variants of MutopiaProject/MutopiaProject#1186 at 853506d6c, engraved and
measured with the tooling of mutopia-fix-1186/ (workflow
.github/workflows/mutopia-fix-1186.yml, unchanged).  Contacts are matched by
the source of the nearest note head (ncompare.py); counts are ended/added
against the parent named.

## Run 51538839583 (success)

| Variant | Parent | Ended | Added | Notes |
| --- | --- | --- | --- | --- |
| ch-tsall | head | 69 | 10 | all 25 TextScript extra-offsets removed |
| ch-ts | head | 67 | 6 | 17 of them (all but 110, 122, 149, 170b, 199, 223b, 308a, 308b) |
| ch-s1e | head | 3 | 7 | Slur extra-offset (0.0 . 2.5), line 322 |
| ch-s1p | head | 4 | 3 | Slur positions (-1.0 . -1.0), line 322 |
| ch-s1 | head | 2 | 1 | both of the first pair |
| ch-s2e | head | 0 | 0 | Slur extra-offset (0.0 . 1.0) |
| ch-s2p | head | 2 | 7 | Slur positions (0.0 . 0.5) |
| ch-s2 | head | 0 | 7 | both of the second pair |
| ch-sall | head | 2 | 7 | all four |
| ch-p161 | head | 0 | 4 | PhrasingSlur positions, line 161 |
| ch-p306 | head | 4 | 10 | PhrasingSlur positions, line 306 |
| ch-pall | head | 4 | 14 | both |
| kp-minbrk | head | 56 | 24 | no minimal-breaking: 4 compression warnings end; pages A4 37 to 40, letter 38 to 41 |
| vd-cresc | head | 0 | 0 | `s2.\cresc s4\!`, `s2.\cresc | s1\!`: 4 unterminated-crescendo warnings end |
| el-lw | head | 6 | 4 | no line-width; the dim. and p contact stays |
| ii11-dt | head | 0 | 0 | dtDown removed |
| ii11-hp | head | 4 | 0 | hpDown and hpUp removed |
| ii04-hp56 | head | 0 | 0 | Hairpin extra-offset of 04, line 56 |
| dand-hs54 | head | 0 | 0 | force-hshift of line 54 |
| dand-hs61 | head | 2 | 0 | force-hshift of line 61 |
| dand-hsall | head | 2 | 0 | both lines |
| dand-hs54on61 | dand-hs61 | 0 | 0 | line 54 after line 61 |

## Run 51540626457 (success)

| Variant | Parent | Ended | Added | Notes |
| --- | --- | --- | --- | --- |
| ch-F1 | head | 66 | 5 | 15 TextScript extra-offsets that cause contacts |
| ch-F2 | ch-F1 | 1 | 1 | first Slur pair; the same contact with another nearest head |
| ch-F3 | ch-F2 | 0 | 10 | PhrasingSlur positions, line 306 |
| ch-F4 | ch-F3 | 6 | 0 | TextScript extra-offsets of line 308 |
| ii11-hpdown | head | 4 | 0 | hpDown only |
