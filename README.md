# MutopiaProject PR 1181 head-first review: engrave its 44 pieces with LilyPond 2.26.0 and trace each contact to its cause

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1181>, head
36f9cc3f0 on a4bde0a20 (the restacked range; all 65 patch-ids match
eee2d24bb..beae94469).  Runner: ubuntu-latest, LilyPond 2.26.0 from Nixpkgs.
Tools (geom.py, measure.py, compare.py, links.py, crops.py, reproduce.sh) come
from mutopia/2026-12-24-review-1180.

## Runs

- 51566142462 (workflow `mutopia-review-1181c.yml`, success): 121 states,
  each of 44 pieces at a4bde0a20 and after each commit that touches it, A4
  and letter, with contacts, warnings, pages, and MIDI compared; the
  reproduce job re-runs convert-ly 2.26.0 and `nix fmt` for the 23 update
  commits.  All 44 pieces engrave at the head; the warnings match the
  description; all updates reproduce apart from their listed hand edits.
- 51574577439 (variants, cancelled by the concurrency group when batch 2 was
  pushed).
- 51575656099 (variants, success): states in
  `mutopia-review-1181c/states-v-run2.json`, diffs in
  `mutopia-review-1181c/variants/`.
- 51614489873 (variants, success): states in
  `mutopia-review-1181c/states-v.json` (d706-L, glad-h, lib-h, d706-LN,
  d706-LT, d706-LM, glad-1, glad-2, glad-r, lib-92).

## Outcome

Variants show that the piece's own code causes these contacts at the head,
which the description calls default or leaves out:

- 10-02-i: `\set doubleSlurs` at lines 326 and 353 (slur through accent, 4
  to 0).
- bmh: `^>` at lines 270 to 275 (accent on staff line 3 per score; `->`
  gives 16 others).
- PS-chopin-25-02: `#(Bogen -.2 1.5 #t)` of bar 67 (slur on stem; removal
  gives slur on beam).
- chopin-op-10-09-wfi: `\hspace #3.8` at lines 566 to 571 (period on bar
  line).
- TheGladiator: `\stemDown` at lines 160 to 165 and `e4\rest` (slur on stem
  3, note head on stem 2, rest 1 per score); lines 35 to 40 (note head on
  stem 1).
- TheInvincibleEagle: `\stemDown`, `\stemUp`, `\tieNeutral` at lines 118 to
  119 (tie on stem 3, tie on flag 2; removal gives 9 others).
- TheLibertyBell: stems at lines 89 to 93 (slur on flag).
- sor_op2_3: stems of lowerVoiceMaggiore (beam on ledger 13, stem on stem
  1); minore overrides (rest on flag, rest on stem).
- TantumErgo: three `\BEAMPOS #'(6.2 . 5.8)` (flag on beam 3, nothing new).
- MWfan: stems at lines 302 to 303 (voice follower on stem 1 of 2).
- D706 (landscape fixed as `"a4landscape"` to measure): `\PINEXO` (all
  hairpin contacts, nothing new), `\NOTEHS` and `\IGNCOLL` (note head on
  stem 36 per score to 1, one more page), `\TSCREXO #'(0 . -2)` at line 874
  (rest on rest, added by ddec5cbde).

Without effect: 10-02-i `^>` to `->`, op. 10/9 avoid-slur and pedal
overrides (not the cause of the 3.1 compression), D706 DYNEXO.
