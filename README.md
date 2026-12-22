<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: final runs of pull request 1180, with the movements of pictures-at-an-exhibition in .ily files and its whole cycle renamed pictures-at-an-exhibition.ly, engraved with the build of each commit and LilyPond 2.26.0

Run 50867168516, at commit b45a1af7d of this branch: the head job of
`.github/workflows/mutopia-fix-1180g.yml`, on `ubuntu-latest`, takes the 37 commits of MutopiaProject#1180
(treewide/other-2) from `mutopia-fix-1180g/head.bundle` onto master
ced93cfb17f53075114cbd4e4e7d9d9505da7047, checks out the head
a3336b336a61a0b31951622c65264969fc5bca3c, and engraves the 13 pieces of
`mutopia-fix-1180g/pieces.txt` with master's own build (`make pieces`,
`check-pieces`, and `check-glyphs` in the shell of the flake, LilyPond
2.26.0, A4 and letter), with a lilypond wrapper that prints its arguments
to the log of each piece.  It then lists the status, the warnings, and the
pages of each piece, compares the MIDI notes with the published MIDI
(`published.sh`, `midi-notes.py`), compares status, warnings, pages, MIDI
note events, and the bytes of every file, zip members unpacked, with the
head job of run 50539482340 (`compare.sh`, `report.sh`, `notes.py`), and
runs the collision scan (`tools/scan.py`) and the gap measurement
(`tools/gaps.py`, `tools/judge.py`) on every PDF file.

The head is 200b6cbe0 rebased onto ced93cfb1, with
881c08d5c MussorgskyM/pictures-at-an-exhibition: move the movements to
.ily files, before the update of the piece, which is regenerated as
42ac7249f.  Its tree is that of the merge of 200b6cbe0 into ced93cfb1
(run 50807243268 of mutopia/2026-12-21-check-1178-1180) except for the
files of pictures-at-an-exhibition that these two commits change.

## Run 50867168516

<https://github.com/yzhou216/runner-sandbox/actions/runs/50867168516>,
succeeded.  The first run, 50866717441, failed at the bundle, which was
made against a newer master.

- The 12 pieces engrave and HaydnFJ/O76/op76-n1 fails at
  `part_template.ly`; `check-glyphs` passes and `check-pieces` fails only
  for op76-n1.
- Against run 50539482340: status and the 160 placed messages are the
  same, and 166 files, zip members unpacked, are byte for byte the same,
  all files of the other 11 pieces among them.
- pictures-at-an-exhibition publishes `-a4-pdfs.zip` and `-let-pdfs.zip`
  with 17 PDF files each, the 16 movements and
  `pictures-at-an-exhibition-all.pdf`, which is byte for byte the
  `pictures-at-an-exhibition-a4.pdf` and `-let.pdf` of run 50539482340,
  and `-mids.zip` with 32 MIDI files: the 16 of the whole, byte for byte
  those of run 50539482340, and one per movement, byte for byte the file
  of the same movement in the whole.  All 32 have the same notes as the
  published files of the same names.  The preview is the first system of
  No. 9, from `baba.ly`, the first score in the order of the build, which
  also gives the header fields: those of run 50807243268 without `title`
  and `subtitle`.
- The movement PDFs engrave without warnings.  Each has the same music
  glyphs and drawn paths as the pages of its movement in the whole.  Page
  1 of the A4 `two-jews.pdf` (3 of 5 gaps between systems at 7.68 staff
  spaces against 8) and page 1 of the letter `il-vecchio-castello.pdf`
  (3 of 5 at 7.91) are compressed without a warning.
- Collisions: the movement PDFs have the hits of the whole at the same
  places, 179 in A4 and 175 in letter, of the same kinds and at the same
  horizontal positions, except in the letter PDFs: `gnomus.pdf` has 2
  more, the 6 of the sextuplets of bars 77 and 81 on the top line of the
  lower staff (0.17 square points each), as in both A4 PDFs, and
  `il-vecchio-castello.pdf` and `catacombae.pdf` lack the contact of a
  dot with a tie of the whole.  The scans and gaps of the other pieces
  are those of run 50539482340.

## Run 50967759349

<https://github.com/yzhou216/runner-sandbox/actions/runs/50967759349>,
succeeded, at fd5352ed3 of this branch.  Run 50928378475, at 8046a078b,
engraved c251863cb, the head with
`pictures-at-an-exhibition-all.ly` renamed `pictures-at-an-exhibition.ly`
on ced93cfb1, before the pull request was put into stack 1224 on
treewide/unfold-repeats (#1178); the runs for 37333fd21 and bf0f986d8
were cancelled.

The engrave job engraves the 13 pieces with the build of each of two
commits: head, 157aa73e45e6b5ced9fbaadc4701a89f21d89e02, the 38 commits
of c251863cb rebased onto
8ccda8cb2a45a63418eb95394ff04c8e5807ee3b of #1178, from
`mutopia-fix-1180g/head.bundle`, and before,
7843fe840baffe192b3c530553dbfa26fb57ab28, the remote head of the branch,
a3336b336 rebased onto 8ccda8cb2 unchanged.  The compare job compares head
with before and before with run 50867168516 (`compare.sh` and the scans),
and the files of pictures-at-an-exhibition across the rename with before
and with run 50807243268 (`renamed.py`).  `published.sh` compares a
published `NAME-all.mid` or `NAME-all-N.mid` as `NAME.mid` or
`NAME-N.mid`.

- Both jobs: the 12 pieces engrave and op76-n1 fails at
  `part_template.ly`; `check-glyphs` passes and `check-pieces` fails only
  for op76-n1.  160 placed messages each.
- Before against run 50867168516: the same status, messages, outputs,
  pages, and MIDI note events; 247 files byte for byte the same.  The
  others are the A4 and letter PDF files of Fantasia, whose tagline names
  "Felix Braun" instead of "Felix.Braun@mail.McGill.ca", and `global.ly`
  in `Fantasia-lys.zip`, from 539403eba of #1220.  The scans differ only
  in the places of the two contacts of glyphs within that tagline.
- Head against before: the same status, messages, outputs, pages, MIDI
  note events, scans, and gaps, with the new names of the whole cycle;
  230 files byte for byte the same.  `pictures-at-an-exhibition.pdf` in
  `-a4-pdfs.zip` and `-let-pdfs.zip` differs from
  `pictures-at-an-exhibition-all.pdf` only in the `/ID` of the PDF
  trailer, which Ghostscript derives from the name of the output file;
  `pictures-at-an-exhibition.mid` to `pictures-at-an-exhibition-15.mid`
  are byte for byte `pictures-at-an-exhibition-all.mid` to
  `pictures-at-an-exhibition-all-15.mid`; `pictures-at-an-exhibition.ly`
  of `-lys.zip` is byte for byte `pictures-at-an-exhibition-all.ly`.  The
  preview and the header fields of head are those of run 50807243268,
  where `pictures-at-an-exhibition-all.ly` was the only score.
- Head against the published MIDI: 8 of 12 pieces have the same notes,
  all 32 files of pictures-at-an-exhibition among them.

## Run 51041889200

<https://github.com/yzhou216/runner-sandbox/actions/runs/51041889200>,
succeeded, at 63c73ef of this branch.  The engrave job engraves the 13
pieces with the build of head,
43c325dbb152aaea8682d956355ba8fe665039d1, the 39 commits of
157aa73e4 with a4be769e2, which removes the bar checks before
`\partial 8` in line 13 of `HWV370-violin-2.ly` and
`HWV370-violin-4.ly`, from `mutopia-fix-1180g/head.bundle`.  The compare
job compares it with job head of run 50967759349 (`PREV_RUN`).

- The 12 pieces engrave and op76-n1 fails at `part_template.ly`;
  `check-glyphs` passes and `check-pieces` fails only for op76-n1.
- Against job head of run 50967759349: the same status except that
  hwv370 has 0 warnings instead of 16, 144 placed messages instead of
  160, without the 16 "bar check failed at: -1/8" of HWV370, and the same
  outputs, pages, MIDI note events, scans, and gaps.  248 files, zip
  members unpacked, are byte for byte the same; the other two are
  `HWV370-violin-2.ly` and `HWV370-violin-4.ly` in `hwv370-lys.zip`.

The head was pushed to MutopiaProject#1180 as 43c325dbb.
