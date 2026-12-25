<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject #1188: text directions and font commands that touch, LilyPond 2.26.0

Fix of MutopiaProject/MutopiaProject#1188 (`treewide/sceaux-2.26`),
the series of `mutopia-fix-1188b/series.bundle` on 5bc90eb86, head
1f3253193 (the trees of 7fbee0baa of
`mutopia/2026-12-24-fix-1188`, reworded).  The workflow and scripts
come from that branch; the jobs of `mutopia-fix-1188b/jobs.json` engrave
the head and variants on ubuntu-latest with LilyPond 2.26.0.

- Round 1: the head (hDs, hDp, hH, colored), and each `^` or font
  command on a text that touches a span bar or system start bar at head
  removed alone (patches/v-*.patch): David `^"Hautbois"` of
  BDFprelude/dessus2-B (vDhb), `^"Flûtes"` of EBAjonathasDavid/dessus2
  (vDfl), and in ADAsaulOmbre/global.ily the `^` (vDsu), `\italic`
  (vDsi), `\right-align` (vDsr), and the self-alignment-X override (vDso)
  of "Samuel disparaît"; Hippolyte `^"Haute-contres"` of
  BCAplutonChoeur (vHhc), `^"Bassons"` of CGIair (vHbs), and the two
  `^"Hautbois"` of EFHgavotte/dessus2 (vHhb5, vHhb9, both vHhb); the
  combinations vDc and vHc.  Jobs ending in p engrave the David parts.
- Round 1, run 51777979680: removing `^` clears the contact of
  "Flûtes" (vDfl, A4 page 86) and of "Bassons" (vHbs, both papers) with
  the same breaks and horizontal note positions; removing `\italic`
  clears that of "Samuel disparaît" (vDsi, letter page 19) but moves
  note heads of that system by up to 0.67 pt; the other variants leave
  the contacts (vDsr and vDso are byte-identical to the head).
- Round 2, on af75d4ae1fd3680cf8f91923b31720b540a1275c (the series with the two `^` removals before the
  updates): heads, convert, check, commits, published.
- Round 2, run 51780827838: the head PDF and MIDI files are
  byte-identical to vDfl, vDflp, and vHbs of round 1; convert reproduces
  both updates; make --keep-going check on strict-ci with the head
  merged exits 0; each commit builds as expected; MIDI 52 of 52 and 96
  of 105 published files have the same notes.  Pushed to #1188 as
  af75d4ae1.
- Round 3, on af75d4ae1 (patches/w-*.patch): `\italic` of "Samuel
  disparaît" (wDsi); each setting of `\markDownEnd` alone (direction
  wMdir, self-alignment-X wMal, padding wMpad) and the `\italic` of its
  one use in BAFguerrier (wMit); the `ly:minimal-breaking` of
  common/layout.ily (wDmb).  Score and parts (p) jobs, colored.
- Round 3, run 51784294144: no `\markDownEnd` setting clears the ink
  of "On reprend le chœur page ..." past the staff; wDsi clears the
  contact of "Samuel disparaît"; wDmbp lowers the compressed pages of A4
  basse and taille.
- Round 4, on 648e29f6f7187fe758dcb94a2ad747a97fe63d9f (the minimal page breaker and the `\italic` of
  "Samuel disparaît" removed before the update): heads; the page-turn
  code (xDpt, xDptr), the ritournelle offsets (xDxo), and the `^` of
  "Flûtes" (xDfl) restored; convert, check, commits, published.
  Run 51786484704: all jobs succeed; heads byte-identical to wDsi and
  wDmbp; check 0; each commit before an add-file commit fails like the
  base.  The series was pushed as 9def3327937e32e3f4bc7c4734a98ccc1f6efae3
  with the same trees and three messages updated from these jobs.
