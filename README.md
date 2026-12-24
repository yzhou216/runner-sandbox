<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Fix round 1186, group rescan-a: appearance code behind the contacts of 14 pieces, removed one kind at a time

Variants of MutopiaProject/MutopiaProject#1186 at 543a231cc (series bundle of
mutopia/2026-12-24-fix-1186), each the head state of its piece with one kind
of code removed, engraved and measured with the tooling of mutopia-fix-1186/
(workflow .github/workflows/mutopia-fix-1186.yml, unchanged).  Contacts are
matched by the source of the nearest note head (ncompare.py); Ended and Added
count contacts of both papers against the head state, the system-start
bracket tips (brtip x stem) included.  Every run below ended in success.

The pieces are Rumores_de_la-caleta, alyabyev-cherubic, beethoven_sextet,
lullaby, september, carcassi-op60-08, DukasVillanelle, vanduyse4, djinns,
TheDyingSwan, ippolitov-ivanov-liturgy, magnetic, and jeanne.

## Run 51546356969, this branch

Ippolitov-Ivanov, head ippolitov-ivanov-liturgy-24-3920113 (814 contacts).

| Variant | Ended | Added | Removed |
| --- | --- | --- | --- |
| ippo-paper | 173 | 74 | `between-system-padding` and `between-system-spacing` of the main file; pages A4 43 to 45, letter 48 to 51 |
| ippo-01-dtx | 4 | 0 | DynamicText X-offset, 01 line 130 |
| ippo-04-dtx | 3 | 4 | DynamicText X-offset, 04 line 153 |
| ippo-09-hbdir | 14 | 0 | HorizontalBracket direction, 09 line 117 |
| ippo-09-hbosp | 0 | 0 | HorizontalBracket outside-staff-priority, 09 line 118 |
| ippo-11-hbdir | 6 | 4 | HorizontalBracket direction, 11 line 88 |
| ippo-11-hboff | 6 | 6 | HorizontalBracket extra-offset, 11 line 90 |
| ippo-11-hbosp | 0 | 0 | HorizontalBracket outside-staff-priority, 11 line 89 |
| ippo-11-tsoff | 0 | 6 | TextScript extra-offsets, 11 lines 36, 37, 40 |
| ippo-12-dtoff | 16 | 0 | DynamicText extra-offsets, 12 lines 103, 215 |
| ippo-12-dtx | 11 | 0 | DynamicText X-offset, 12 line 479 |
| ippo-13-lyroff | 10 | 0 | LyricText and LyricHyphen extra-offset, 13 lines 195, 197 |
| ippo-15-hbdir | 10 | 0 | HorizontalBracket direction, 15 line 404 |
| ippo-15-hbosp | 0 | 0 | HorizontalBracket outside-staff-priority, 15 line 405 |
| ippo-17-dtx | 2 | 0 | DynamicText X-offset, 17 line 251 |
| ippo-18-restpos | 10 | 1 | Rest staff-position, 18 lines 258, 267 |
| ippo-ao-01, -04, -06, -07, -09 to -18 | 0 | 0 | alignment-offsets of each movement; render unchanged, one convert-ly note fewer each |

## Run 51549787427, branch mutopia/2026-12-24-fix-1186-rescan-a-2

| Variant | Ended | Added | Removed |
| --- | --- | --- | --- |
| rum-slur407 | 2 | 0 | Slur direction `_(`, line 407 |
| rum-phslur188 | 2 | 0 | PhrasingSlur direction `_\(`, line 188 |
| rum-tbtr | 0 | 109 | TupletBracket transparent, lines 49, 335 |
| aly-ao | 0 | 0 | alignment-offsets, line 242; one convert-ly note fewer |
| aly-pad | 0 | 0 | `between-system-padding`, line 7 |
| aly-count | 6 | 4 | `system-count` and `page-count`, lines 8, 9 |
| beet-paper | 12 | 8 | score.ly system spacing, lines 31, 32; compressed page ends; letter 19 to 20 pages |
| beet-h11-dolce, beet-v13-atempo, beet-h13-atempo | 0 | 0 | `_\markup` to `-\markup` |
| lull-dlspad | 7 | 7 | DynamicLineSpanner padding, lines 5, 136, 146; brtip and hline only; adds a compressed page |
| sep-timesig | 4 | 0 | `\set Score.timeSignature = #'(4 . 4)`, lines 49, 72, 95, 118 |
| sep-tsstyle | 4 | 0 | TimeSignature style numbered, line 6 |
| sep-dlspad | 8 | 4 | DynamicLineSpanner padding, line 5; letter 7 to 6 pages |
| dukas-piano-stemdir | 30 | 45 | stem directions of PianoNotes.ily |
| dukas-piano-slur411 | 2 | 14 | Slur direction `_(`, PianoNotes line 411 |
| dukas-horn-avoidslur | 1 | 60 | Script avoid-slur, HornNotes line 7 |
| dukas-horn-phpos | 1 | 3 | PhrasingSlur positions, HornNotes lines 28, 35 |
| dukas-horn-slur22 | 1 | 0 | Slur direction `^(`, HornNotes line 22 |
| vd-voicesw | 2 | 32 | voice switches, lines 572, 576, 580, 661, 662 |
| swan-raise, swan-stem319, swan-stem503 | 0 | 0 | markup `\raise`, `\stemUp`, `\stemDown`; render unchanged |
| carc08-stemup | 2 | 0 | `\stemUp`, line 41; 50 warning lines added |
| carc08-stemdir | 2 | 6 | `\stemUp` and `\stemDown`, lines 41, 79; 58 warning lines added |
| mag-stem251 | 4 | 3 | `\stemDown` and `\stemUp`, lines 251, 252 |
| mag-tiedown | 0 | 0 | `\tieDown`, line 567 |
| dj-slurup | 36 | 0 | `\slurUp`, lines 725, 953 |
| dj-stemup-rh | 4 | 6 | `\stemUp`, lines 728 to 937 |
| dj-slurneutral | 4 | 0 | `\slurNeutral`, lines 739, 943 |
| dj-lh-stem | 0 | 54 | left-hand stem directions, lines 1009 to 1129 |
| dj-lh-stemc | 0 | 0 | stem directions, lines 1028, 1034; 2 warning lines added |
| jeanne-rest | 12 | 0 | all pitched rests |
| ippo-11-hbboth | 6 | 0 | HorizontalBracket direction and extra-offset, 11 lines 88, 90 |
| ippo-combo | 209 | 70 | every Ippolitov-Ivanov removal that ended a contact in run 51546356969 |

## Run 51552199576, branch mutopia/2026-12-24-fix-1186-rescan-a-3

| Variant | Ended | Added | Removed |
| --- | --- | --- | --- |
| jeanne-rest5 | 12 | 0 | pitched rests, lines 52, 96, 104, 115, 185 |
| dukas-piano-stem-rh | 26 | 4 | stem directions of the right hand, PianoNotes lines 11, 13, 78, 82 |
| dukas-piano-stem-lh | 28 | 66 | stem directions of the left hand, PianoNotes lines 410 to 491 |
| vd-voicesw-661 | 2 | 6 | voice switches, lines 661, 662 |
| mag-stem251a | 4 | 3 | `\stemDown`, line 251 |
| mag-stem252 | 1 | 6 | `\stemUp`, line 252 |
| dj-slurup725 | 36 | 0 | `\slurUp`, line 725 |
| ippo-min | 209 | 70 | ippo-paper, ippo-11-hbboth, ippo-12-dtoff, ippo-13-lyroff, ippo-18-restpos; same contacts as ippo-combo |

## Run 51588641452, branch mutopia/2026-12-24-fix-1186-rescan-a-4

| Variant | Ended | Added | Removed |
| --- | --- | --- | --- |
| dukas-horn-phslur42 | 2 | 2 | PhrasingSlur direction `^\(`, HornNotes line 42; the same contact renamed |
| dukas-piano-slur76 | 4 | 7 | Slur direction `^(`, PianoNotes line 76 |
| dukas-piano-stem71 | 0 | 2 | stem directions, PianoNotes lines 71, 72, 77; 10 warning lines added |
| dukas-piano-stem430 | 8 | 1 | stem directions, PianoNotes lines 430, 431, 433, 434 |
| dukas-piano-slur430 | 0 | 8 | Slur direction `_(`, PianoNotes lines 430, 433 |
| swan-dlspad | 4 | 5 | DynamicLineSpanner padding, six lines; tuplet brackets only, one arpeggio; pages 7 to 6 |
| mag-stem492 | 0 | 0 | `\stemDown` and `\stemUp`, lines 492, 493 |
| sep-tsopad40 | 0 | 0 | TextScript outside-staff-padding, line 40 |
| sep-tspad | 5 | 1 | TextScript padding, line 4; letter 7 to 6 pages |

## Run 51588914560, branch mutopia/2026-12-24-fix-1186-rescan-a-5

| Variant | Ended | Added | Removed |
| --- | --- | --- | --- |
| carc08-voices | 4 | 0 | `\stemUp` and `\stemDown` of lines 41, 79 replaced by `\voiceOne` and `\voiceTwo`; no warnings |

## Run 51589298021, branch mutopia/2026-12-24-fix-1186-rescan-a-6

| Variant | Ended | Added | Removed |
| --- | --- | --- | --- |
| dj-tbvis | 0 | 0 | TupletBracket bracket-visibility, lines 31, 722 |
| mag-tspad | 0 | 0 | TextScript padding, line 39 |
