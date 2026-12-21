<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: pull requests 1178 and 1180 merged into master ced93cfb1, engraved with LilyPond 2.26.0 and the build of master, against their last final runs

Each job of `.github/workflows/mutopia-check-1178-1180.yml`, on
`ubuntu-latest`, merges the head of one pull request into master
ced93cfb17f53075114cbd4e4e7d9d9505da7047, checks that the merge has the
tree that `git merge-tree` gives locally, and engraves the pieces that the
pull request touches with master's own build (`make pieces`,
`check-pieces`, and `check-glyphs` in the shell of the flake, LilyPond
2.26.0, A4 and letter).  A lilypond wrapper only prints its arguments to
the log of each piece, as in the runs compared with.
`mutopia-check-1178-1180/compare.sh` compares status, placed warnings,
the files of `dist/ftp`, the pages of each PDF, the note events of each
MIDI file (`notes.py`), and the bytes of every file, zip members unpacked,
with the last final run that the description of the pull request names,
and renders each PDF file that differs.

| Job | Pull request, head | Merged tree | Compared with |
|---|---|---|---|
| merge 1178 | #1178 treewide/unfold-repeats, 3b6945db1 | c9e40af7b | final job of run 50076196859 (evidence-final), and run 49805988601 (evidence-new, 81d8f394f) for the PDF files that differ |
| merge 1180 | #1180 treewide/other-2, 200b6cbe0 | 2ddb92d25 | head job of run 50539482340 (review-head) |

## Run 50807243268

<https://github.com/yzhou216/runner-sandbox/actions/runs/50807243268>,
both jobs succeeded.

- merge 1178: the 46 pieces engrave, `check-pieces` and `check-glyphs`
  pass.  Status, the 20 placed warnings, the pages of the 136 PDF files,
  and the note events of the 50 MIDI files are the same as in run
  50076196859, and 170 files are byte for byte the same.  The 16 PDF files
  of DiabelliA/O163 differ on page 1, and on page 2 of the A4 scores of
  s1-3, s2-1, and s2-4: they lack "A. Diabelli" above the title, since
  master includes catalog/composers.ily only for a piece whose files set
  no composer, and the score headers of O163 set one.  Each renders and
  reads the same as in run 49805988601, before the tooling of #1176
  printed the composer of the catalog.
- merge 1180: the 12 pieces engrave and HaydnFJ/O76/op76-n1 fails at
  `part_template.ly`; `check-glyphs` passes and `check-pieces` fails only
  for op76-n1.  Status, the 160 placed messages, the 60 output files, the
  pages of the 44 PDF files, the note events of the 43 MIDI files, and all
  186 files, zip members unpacked, are the same as in run 50539482340.
