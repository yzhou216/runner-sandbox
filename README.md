# Mutopia Project: fix round of pull request 1180 (treewide/other-2), 9aa1d9321 to 9a3262196 and 212a2b14a, variants of the appearance code at every ink contact and the new heads engraved with LilyPond 2.26.0

Pull request: <https://github.com/MutopiaProject/MutopiaProject/pull/1180>,
old head 9aa1d9321571318560955ce365f2950d062ed7ce, new head
9a326219664f02888f5df73b6b65aa9117b84c92, both on treewide/unfold-repeats
at c2acfd8f88ed448bcd3ef4756d13db1bed128005.  The review that started the
round is on `mutopia/2026-12-23-review-1180c`.  A follow-up adds a commit
that removes the line breaks of bars 57 to 71 of rach-prelude23-05, in the
head 212a2b14ac9d2be6a6e877040109ab286ae6c032 on the same base.  The
branch was pushed as eee2d24bb034d9d7bcdd36a0c28e6b970afeeeaf, with the
trees of 212a2b14a commit for commit and a new message for 951470b0d,
now 247f09780.

Runner: ubuntu-latest, LilyPond 2.26.0 from the flake of each commit.

`mutopia-fix-1180k/` holds the workflow scripts, taken from the review:

- `states.json`: the states of the run, each a commit, a parent state, and
  an optional patch in `variants/`.  The engrave job builds each with
  point-and-click links into the converted sources, which keep the line
  numbers of the repository, except the `plain-*` states.
- `measure.py` and `geom.py`: ink contacts from PyMuPDF drawings and font
  outlines (shapely; a contact touches when the shapes share area or their
  distance is 0), contacts hidden under whiteout, gaps between staves and
  systems, pages, and MIDI notes.  `links.py` maps each object to its
  point-and-click link.
- `compare.py`, `crops.py`, and `crops-all.sh`: each state against its
  parent, with crop sheets.
- `reproduce.sh`: convert-ly 2.26.0 and `nix fmt` on the parent of each
  update commit in `updates.txt`, against the commit.
- `head.bundle` and `strict.bundle`: the unpushed commits of the new head
  and of its merge into `strict-ci`; at the last commit, 212a2b14a and
  449d11814 on 547004955.
- `final.txt`: `true` where the reproduce and strict jobs run.
- `pieces.txt`: the 12 piece directories.

## Runs

- 51447817522: maps the contacts of 9aa1d9321 and engraves v-hwv-rest2,
  v-mf-rest, v-cat-seg1, v-erl-pb, v-pict-forza, and v-trav-dls, and the
  review states erl-0, erl-2, pict-3, and pict-4; success.
- 51452285902: engraves the variants of the appearance code at the
  contacts of Catacombae, Baba Yaga, The Great Gate of Kiev, Il Vecchio
  Castello, rach-prelude23-05, Erlkoenig_alt, Fantasia, Traviata_13, and
  Veni_Creator; success.
- 51455494095: engraves v-pict-slurup-brio4 and v-pict-tupup-lower;
  success.
- 51457561934: engraves v-rach-acc457-tie452; success.
- 51459153069: engraves the 12 pieces at 9aa1d9321 and at 9a3262196, with
  and without point-and-click links, both paper sizes, reproduces the four
  update commits, and runs `make --keep-going check` on the merge of
  9a3262196 into `strict-ci`; success.
- 51494379668: engraves rach-prelude23-05 at 9a3262196 without the
  `\break` and `\noBreak` of bars 65 to 70 (v-rach-brk) and also without
  the `\break` after bar 59 (v-rach-brk-all); success.
- 51496304260: engraves the 12 pieces at 9a3262196 and at 212a2b14a, with
  and without point-and-click links, both paper sizes, reproduces the
  update commits of Erlkoenig_alt and Traviata_13, and runs
  `make --keep-going check` on the merge of 212a2b14a into `strict-ci`;
  success.

## Outcome

- All 36 states of run 51459153069 engrave.  The warnings are those of
  9aa1d9321, and no MIDI file differs between 9aa1d9321 and 9a3262196.
- The four update commits reproduce, with the hand edits of 9aa1d9321.
- `make --keep-going check` on 8e2ebdc2d exits 0, with no failed piece and
  no missing glyph.
- v-rach-brk-all removes the over-full system of bars 69 to 71 of the A4
  score and 7 contacts and adds none; v-rach-brk removes the over-full
  system and adds three eighth flags on ledger lines in bars 64 to 66 of
  the A4 score.  Both keep the MIDI files.
- All 36 states of run 51496304260 engrave, with the warnings of
  9a3262196; no MIDI file differs, and only the pages of rach-prelude23-05
  change.  The two update commits reproduce, and `make --keep-going check`
  on 449d11814 exits 0, with no failed piece and no missing glyph.
- Contacts that census.py keeps after the exclusions, and the variants
  behind each new commit and each piece of appearance code that stays, are
  listed in the description of the pull request.

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->
