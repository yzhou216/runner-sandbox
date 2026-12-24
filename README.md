<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Fix round 1186, group small, rescan: Chopin Op. 9 No. 2 and Kopprasch Op. 6

Rescan of MutopiaProject/MutopiaProject#1186 at round1186d 543a231cc.  The
states and variants are engraved and measured with the tooling of
mutopia-fix-1186/ (workflow .github/workflows/mutopia-fix-1186.yml,
unchanged).

Contacts are matched by the source of the nearest note head (ncompare.py).
Counts are ended/added against the parent named, A4 and letter summed.

The states:
- ch3: chopin_nocturne_op9_n2-2-da74e31 plus ch-ped2, ch-fpa and ch-tup.
- ch4: ch3 plus the first Slur positions of line 318 removed.
- Kopprasch head: KoppraschEtudesOp6-3-d4bc772.

## Run 51550608612 (branch mutopia/2026-12-24-fix-1186-small-2, success)

| Variant | Parent | Ended | Added | Change |
| --- | --- | --- | --- | --- |
| ch3 | da74e31 | 158 | 2 | ch-ped2, ch-fpa, ch-tup |
| ch3-fpaca | ch3 | 3 | 0 | \center-align of \fpa |
| ch3-pptca | ch3 | 1 | 0 | \center-align of \ppt |
| ch3-akg | ch3 | 1 | 1 | Beam auto-knee-gap, line 231 |
| ch3-s1e | ch3 | 2 | 7 | first Slur extra-offset, line 318 |
| ch3-s1p | ch3 | 4 | 0 | first Slur positions |
| ch3-s2e | ch3 | 0 | 0 | second Slur extra-offset |
| ch3-s2p | ch3 | 2 | 6 | second Slur positions |
| ch3-se | ch3 | 2 | 7 | both extra-offsets |
| ch3-sp | ch3 | 6 | 8 | both positions |
| ch3-sall | ch3 | 1 | 7 | all four Slur overrides |
| ch3-slurup | ch3 | 2 | 21 | \slurUp |
| ch3-sallup | ch3 | 8 | 11 | all four and \slurUp |
| ch3-ppp | ch3 | 0 | 0 | TextScript extra-offset of the ppp, line 220 |
| ch3-tupup | ch3 | 0 | 0 | \tupletUp, line 178 |
| ch3-tupupb | ch3 | 0 | 4 | \tupletUp and TupletBracket extra-offset |
| ch3-did178 | ch3 | 2 | 12 | \did, line 178 |
| ch3-297 | ch3 | 0 | 0 | \oneVoice \stemUp, line 297 |
| k33-akg | head | 8 | 0 | kopp33 Beam.auto-knee-gap |
| k54-v1 | head | 0 | 0 | kopp54 \voiceOne |
| k54-fs | head | 0 | 0 | kopp54 \set fontSize |
| k-accst | head | 28 | 39 | the 58 \accidentalStyle modern lines |

## Run 51552346200 (branch mutopia/2026-12-24-fix-1186-small-3, success)

| Variant | Parent | Ended | Added | Change |
| --- | --- | --- | --- | --- |
| ch4 | ch3 | 4 | 0 | first Slur positions |
| ch4-s1e | ch4 | 0 | 4 | first Slur extra-offset |
| ch4-s2e | ch4 | 0 | 0 | second Slur extra-offset |
| ch4-s2p | ch4 | 2 | 8 | second Slur positions |
| ch4-s2 | ch4 | 0 | 8 | second Slur, both |
| ch4-ppp | ch4 | 0 | 0 | ppp offset |
| ch4-s2pppp | ch4 | 2 | 4 | second positions and ppp offset |
| ch4-s2ppp | ch4 | 2 | 4 | second Slur, both, and ppp offset |
| ch4-slurup | ch4 | 2 | 25 | \slurUp |
| ch4-sall | ch4 | 0 | 10 | the other three Slur overrides |
| ch4-sallppp | ch4 | 2 | 6 | the three and the ppp offset |
| ch4-sallupppp | ch4 | 4 | 0 | the three, \slurUp and the ppp offset |
| ch3-didtb | ch3 | 2 | 4 | \did and TupletBracket extra-offset |
| ch3-didtub | ch3 | 2 | 4 | \did, \tupletUp and TupletBracket extra-offset (same pages as ch3-didtb) |

## Run 51587439956 (branch mutopia/2026-12-24-fix-1186-small-4, success)

| State | Parent | Ended | Added | Change |
| --- | --- | --- | --- | --- |
| st1 | ch3 | 4 | 0 | \center-align of \fpa and \ppt |
| st2 | st1 | 4 | 0 | first Slur positions |
| st3 | st2 | 2 | 8 | second Slur positions |
| st4 | st3 | 4 | 0 | ppp offset |
| st5 | st4 | 4 | 6 | both Slur extra-offsets |
| st6 | st5 | 8 | 0 | \slurUp |
| st7 | st6 | 2 | 12 | \did, line 178 |
| st8 | st7 | 8 | 0 | \tupletUp and TupletBracket extra-offset |
| st4-s1e | st4 | 2 | 4 | first Slur extra-offset |
| st4-s2e | st4 | 2 | 2 | second Slur extra-offset |
| st4-up | st4 | 6 | 14 | \slurUp |
| fin6 | ch3 | 12 | 0 | st6 against ch3 |
| fin8 | ch3 | 14 | 4 | st8 against ch3 |
