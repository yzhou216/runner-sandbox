<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1188 (treewide/sceaux-2.26): review engravings, commits, variants, convert-ly reproduction, and published MIDI with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1188> at
a996d09d3 (restack of 730fa27a..adc5a9c23 onto #1186 eb893bfb0, same
patch-ids).  Tooling in `mutopia-review-1188/` and
`.github/workflows/mutopia-review-1188.yml` is adapted from
`mutopia/2026-12-24-review-1191`: `jobs.json` names each job (commit,
pieces, dropped entry files, patches, locale), `engrave.sh` engraves it
A4 and letter with the build of the tree, and a colored second pass is
scanned for contacts.  `convert.sh` reproduces the update commits with
convert-ly 2.26.0 and nix fmt, `published.sh` compares MIDI notes with
the files on www.mutopiaproject.org, and `optest.sh` prints the types of
the part and paper-size options.

## Runs

- 51566059663 (96e1d69): heads hDs (DavidEtJonathas score), hDp1, hDp2
  (parts), hH; C.UTF-8 heads uDs, uH; add-file commits 9aaf955f6 and
  aa2908243 in C (cDc, cHc) and C.UTF-8 (cDu, cHu); variants vDhdr
  (no bookpart header code) and vDstaff (old staffStart placement);
  convert, published, and check (strict-ci 945bd2136 contains the head).
- 51568718497 (e5e3420): variants vHpad (no InstrumentName padding 0 in
  Hippolyte), vHopt (no ly:minimal-breaking in Hippolyte), vHsp and vDsp
  (no converted spacing lines), vDpt1 and vDpt2 (no page-turn code in
  part.ly and part-bc.ly).
- 51571151017 (721aec0): optest.

## Outcome

- cDc, cHc: check-pieces exits 2, make-regexp "Invalid preceding
  regular expression"; cDu, cHu, uDs, uH exit 0; PDFs and MIDI of cDu
  and uDs, and of cHu and uH, byte-identical.
- convert: tools change 30 and 151 files; the remaining differences are
  exactly the hand edits the update messages list.
- published: DavidEtJonathas 52 of 52, HippolyteEtAricie 96 of 105 MIDI
  files with the same notes.
- Head warnings match the description.  Collisions: score 468 (A4), 475
  (letter); parts up to 457; Hippolyte 1042 each.  Compressed pages:
  score 13 and 10, Hippolyte 24 and 15, parts 1 or 2 each.
- vDhdr: title page again before each act (135 and 140 pages).  vDstaff:
  incipits piled above the system.
- vHpad: removes all 45 KeySignature and SystemStartBracket contacts per
  paper and adds none.  vHopt: A4 pages 15, 18, 54, 73, 84 and letter 51,
  61, 110, 127, 167, 176, 177 change and lose compression; 56, 150 (A4)
  and 65, 112, 178 (letter) compressed instead.  vHsp, vDsp: more
  compressed pages.  vDpt1, vDpt2: the 1560 "page-turnable place"
  programming errors disappear.
- optest: -dpart, --define-default=part and paper-size give strings;
  each part option warns "no such program option".
