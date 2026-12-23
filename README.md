# Mutopia Project: third fresh review of pull request 1180 (treewide/other-2) at 9aa1d9321, every commit and its parent engraved with LilyPond 2.26.0, ink contacts measured from the vector geometry of the PDFs

Pull request: <https://github.com/MutopiaProject/MutopiaProject/pull/1180>,
head 9aa1d9321571318560955ce365f2950d062ed7ce, on treewide/unfold-repeats
at c2acfd8f88ed448bcd3ef4756d13db1bed128005.

Runner: ubuntu-latest, LilyPond 2.26.0 from the flake of each commit.

`mutopia-review-1180c/` holds the workflow scripts:

- `states.json`: the base, every commit of the pull request with the piece
  it changes, and the variants, each a patch in `variants/`.
- `measure.py` and `geom.py`: ink contacts from PyMuPDF drawings and font
  outlines (shapely, 0.05 pt query distance; a contact touches when the
  shapes share area or their distance is 0), gaps between staves and
  systems, pages, and MIDI notes.
- `compare.py`, `crops.py`, and `crops-all.sh`: each state against its
  parent, with crop sheets of the head contacts and of the added and
  removed ones.
- `reproduce.sh`: convert-ly 2.26.0 and `nix fmt` on the parent of each
  update commit, against the commit.

## Runs

- 51355502744: engraves the 79 states; success.
- 51426963947: measures the PDFs of 51355502744 again with the classifier
  of LilyPond 2.26 paths; success.
- 51430727784: measures again, counting contacts between glyphs that
  LilyPond 2.26 writes in one text span, and engraves v-pict-ppp and
  v-pict-pppx (Bydlo without `\adjustPpp` or its X-offset); success.
- 51434150058: engraves v-cond-fer (Titelouze-Conditor without the
  extra-offset of the last fermata of the tenor); success.
- 51354885711: cancelled.  51369803423: fetch, failed on size.
  51420730064 and 51423678498: fetch, success; their files are in
  `mutopia-review-1180c/results/`.

## Outcome

Not ready.  All four update commits reproduce, every removal commit
changes no MIDI note, and the warnings and page counts match the
messages.  But:

- At b27ae275a, the ppp of bar 50 of rach-prelude23-05 touches a note head
  on page 5 of the A4 score (0.06 sq pt), which the message denies.
- 7cbb27a41 makes the slur from bar 15 of Catacombae cross a tie at the
  start of bar 16 (0.83 sq pt, both paper sizes), which neither the
  message nor the description reports.
- The extra-offset of the last fermata of the tenor of Titelouze-Conditor
  puts it on the breve of the alto (A4); v-cond-fer removes the contact
  and adds none.
- The first system of page 2 of MF17-ArieScore.pdf runs 38.7 pt past the
  right margin (A4) without a warning.
- Contacts below 0.15 sq pt and between slurs and ties are missing from
  the description.

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->
