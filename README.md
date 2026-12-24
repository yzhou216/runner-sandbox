<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of pull request 1181 at e5db2bfbf, its states and variants without appearance code, engraved with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1181> at
head e5db2bfbf97903549c163cb20b9ecb3856cc55f7 on base 9a3262196 (the
head of #1180).  Every job ran on `ubuntu-latest` with the Nix
development shell of the commit under test, which provides LilyPond
2.26.0.  Measurements use pymupdf, fontTools, and shapely on the vector
paths and glyph outlines of the PDFs.

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/51480521903>
  (`mutopia-review-1181/`): 42 states, the base, the head, every commit
  of PS-chopin-25-02, and variants of the other fix commits; statuses,
  warnings, `make check-pieces` and `check-glyphs`, MIDI notes, and marks
  of PS-chopin-25-02.  Success.  Contacts of the head stopped after
  BachJS/BWV1002/partita-1, since one PDF with a TrueType font raised
  an exception.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51485890846>
  and <https://github.com/yzhou216/runner-sandbox/actions/runs/51487461398>
  (`mutopia-review-1181-measure/`): the head PDFs of 51480521903 measured
  again, with errors kept per page and TrueType fonts read; 0 page errors,
  contacts, triage, and crops.  Success.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51490440265>,
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51491556865>, and
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51492296928>
  (`mutopia-review-1181-v/`): the head with one piece of appearance code
  removed in each variant.  Success; MIDI identical to the head in every
  variant.

## Outcome

- EmmettDD/bmh: without `\dynamicUp` and `\dynamicNeutral` around the
  cross-staff pp of `pianoChorusUpAB` (bmh-v4), the pp no longer prints
  on the accent and the staff line on pages 4 and 7 of both scores.  The
  dynamic nudges (bmh-v1 to bmh-v3) are not behind it.
- SchubertF/D962/SchubertF-D962-TantumErgo: without the DYNEXO offsets
  (tantum-d), all 16 contacts of dynamics with hairpins, stems, bar lines,
  staff lines, and accidentals go away, and no contact appears.
- SchubertF/D706/SchubertF-D706-Psalm23: without the RESTEXO offset
  (d706-rest), the rest it moves at line 1037 no longer touches a note
  head; without the DYNEXO offsets (d706-dyn), the f of page 16 no longer
  touches "dimin.", but two other dynamics touch staff lines.
- JarmanT/Lyngham, ChopinFF/O10/chopin-op-10-09-wfi, and the `Bogen` of
  bar 67 of PS-chopin-25-02: removing the override adds a contact, so the
  code works.  The `avoid-slur` override of bar 67 of PS-chopin-25-02 has
  no effect.
