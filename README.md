<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Removal of appearance code at contacts in 13 pieces of the #1186 series at 543a231cc

Each variant is a head state of the series at 543a231cc (sandbox base
branch mutopia/2026-12-24-fix-1186, 3ae66f8) with one kind of appearance
code removed from one file; it is compared with its head state in the same
run by nearest-head matching of contacts.  Patches are under
`mutopia-fix-1186/patches/`, rows in `mutopia-fix-1186/variants.tsv`.

## Runs

- 51550477576 on mutopia/2026-12-24-fix-1186-rescan-b (53e7c6d08): 42
  variants and their 12 head states; all states ok.
- 51552638733 on mutopia/2026-12-24-fix-1186-rescan-b-2 (62a89670e): 3
  follow-up variants and their 3 head states; all states ok.
- 51588857402 on mutopia/2026-12-24-fix-1186-rescan-b-3 (24a0a0ebd): 7
  variants without the global SpacingSpanner spacing-increment override of
  7 Schubert pieces and their 7 head states; all states ok.
- 51589652996 on mutopia/2026-12-24-fix-1186-rescan-b-4 (53839a07b):
  ElCapitanMarch without merge-differently-dotted and its head state; all
  states ok.

## Tool fix

`measure.py`: a page with staves is not turned.  Single-system score pages
of MozartK622 have more long bar lines than staff lines and were measured
as turned, which made every staff line an `hline` (head state 9460
contacts, 5786 of them `hline`; after the fix 1620 contacts, no `hline`).

## Outcomes

Ends = contacts of the head state that the variant ends; adds = contacts
the variant adds; counts are A4 plus letter.

| Variant | Piece | Ends | Adds | Outcome |
| --- | --- | --- | --- | --- |
| ama-pp | amaryllis | 5 bar x dyn | 0 | causes |
| d7331-clef | D733-1 | 2 clef x dot, stem | 0 | causes; CLEFBASS markup then floats |
| d7331-tsb | D733-1 | 8 dyn x sforzato | 0 | causes |
| d7333-clef | D733-3 | 2 clef x dot | 0 | causes; CLEFBASS markup then floats |
| d7333-tsb | D733-3 | 4 dyn x sforzato | 0 | causes |
| sul-stem | Suleika-2 | 0 | 0 | kept |
| d8992-voice | D899-2 | 0 | 0 | kept |
| d8992-tie | D899-2 | 2 curve x dot | 0 | causes |
| d8994-pspos | D899-4 | 7 beam x phslur | 0 | causes |
| d8994-pshlim | D899-4 | 0 | 0 | kept |
| d8994-beam | D899-4 | 8 beam x phslur | 5 dyn x stem, tuplet number | causes, adds |
| d8994-psbeam | D899-4 | 8 beam x phslur | 5 (as d8994-beam) | causes, adds |
| d8994-stacc | D899-4 | 0 | 4 staccatissimo x staff | kept |
| sousa-stem | Washington Post | 4 marcato x staff | 0 | causes |
| trav-slur | Traviata_11 | 20 curve x stem | 0 | causes |
| trav-dbl | Traviata_11 | 4 slur x sforzato | 0 | causes |
| gav-stem | Gavotte | 16 | 1 acc x slur | causes; 68 voice warnings |
| gav-voice | Gavotte | 16 (as gav-stem) | 0 | causes; no warnings |
| gav-pp | Gavotte | 3 bar x dyn | 0 | causes |
| ss-space | SaintSaensRomance | 26 (letter) | 25 | mixed; A4 Piano 5 to 3 pages |
| k-bn1-cue | MozartK622 | 6 curve x ledger | 0 | causes |
| k-bn2-cue | MozartK622 | 6 curve x ledger | 0 | causes |
| k-c1-cue | MozartK622 | 1 acc x curve | 0 | causes |
| k-c2-cue | MozartK622 | 2 acc x curve | 0 | causes |
| k-v1-slur | MozartK622 | 8 curve x turn | 0 | causes |
| k-cb-slur | MozartK622 | 0 | 6 | kept |
| k-vc-slur | MozartK622 | 1 | 6 | kept |
| k-a-voice | MozartK622 | 16 head x staccato | 1 curve x turn | causes |
| k-a-stem | MozartK622 | 19 | 16 beam x staccato, flag x flag | mixed |
| k-a-voicestem | MozartK622 | 16 (as k-a-voice) | 1 (as k-a-voice) | stem commands add nothing |
| k-a-slur | MozartK622 | 15 curve x turn | 44 | kept |
| k-a-turn | MozartK622 | 0 | 9 | kept |
| o-c12-stem | MendelssohnOctet | 4 acc x phslur | 0 | causes |
| o-v12-stem | MendelssohnOctet | 0 | 0 | kept |
| o-va11-stem | MendelssohnOctet | 4 acc x slur | 0 | causes |
| o-va21-stem | MendelssohnOctet | 4 acc x slur | 0 | causes |
| o-va11-dbl | MendelssohnOctet | 6 acc x slur, slur x flag | 0 | causes |
| o-va21-dbl | MendelssohnOctet | 2 slur x flag | 0 | causes |
| o-v21-dbl | MendelssohnOctet | 11 slur x slur | 0 | causes |
| o-v31-dbl | MendelssohnOctet | 0 | 0 | kept |
| o-v34-dbl | MendelssohnOctet | 0 | 0 | kept |
| o-v41-dbl | MendelssohnOctet | 1 slur x flag | 0 | causes |
| o-v14-prio | MendelssohnOctet | 0 | 0 | kept |
| o-v34-prio | MendelssohnOctet | 0 | 0 | kept |
| o-v11-slur | MendelssohnOctet | 10 curve x ledger | 0 | causes |
| sp-d717 | Suleika-2 | 2 acc x slur | 4 | kept; 14 to 13 pages |
| sp-d7331 | D733-1 | 2 bar x text | 0 | causes |
| sp-d7332 | D733-2 | 0 | 0 | kept |
| sp-d7333 | D733-3 | 0 | 0 | kept |
| sp-d743 | D743 | 2 acc x slur | 0 | causes |
| sp-d8992 | D899-2 | 2 bar x dyn | 7 | kept; A4 11 to 12 pages |
| sp-d8994 | D899-4 | 12 | 13 | kept; A4 12 to 13, letter 12 to 15 pages |
| elc-merge | ElCapitanMarch | 0 | 0 | kept |

No variant changes page counts or compressed pages except ss-space,
sp-d717, sp-d8992, and sp-d8994, and no variant changes warnings except
gav-stem.
