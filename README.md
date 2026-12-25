<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1218 (catalog-keys) at 1547ed0e8: per-commit engravings, rebase onto master 6cf8b654c, and scratch pieces with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1218>,
d3de81b29..1547ed0e8 (81ae0a181, 41ae3c15d, b8cb8e8c6, 1547ed0e8), on
ubuntu-latest with LilyPond 2.26.0 of the project's flake.

## Runs

- 51703525723: `states` engraved every state (status ok everywhere) but
  its compare step stopped at the first log difference, which was only
  the temporary path; `scratch` ran engrave-piece.sh of the head on 17
  scratch pieces under ftp/BachJS/zz-* and with a broken
  catalog/composers.scm.
- 51704589867: `states` again with logs compared without temporary paths.

## Outcome

- Each piece commit and its parent, the head and the base, master
  6cf8b654c and the PR cherry-picked onto it: every A4 and letter PDF,
  MIDI file, and preview is byte-identical; logs are the same.  Only the
  source zip of ElgarE/there-is-sweet-music changes (Elgar-A2.ly loses
  its header).  ChopinFF/O18/chopin-waltz-op18 engraves the same at
  master and on the rebase, status ok.
- `make --keep-going check` for the pieces passes at the head and on the
  rebase (with chopin-waltz-op18).
- Scratch pieces: unknown keys fail before LilyPond (sets composer, no
  composer, second assignment on a line, after a block comment, #"KEY",
  tabs and a space in the file name, a stray .ily, braced); the named
  limits pass; a Guile failure exits 1 with no metadata.
