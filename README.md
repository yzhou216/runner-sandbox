<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: second fresh review of pull request 1181 (treewide/syntax) at beae94469, each commit and its parent engraved with LilyPond 2.26.0, contacts by grob

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1181> at
beae944698ee029cace6bdb198c5d0716962e5aa, on treewide/other-2 at
eee2d24bb034d9d7bcdd36a0c28e6b970afeeeaf.

`mutopia-review-1181b/` holds the scripts, taken from
`mutopia/2026-12-24-review-1189` (engrave.sh, wrap.sh, color.scm,
scan.py, classify.py, gaps.py, pagehash.py, midi-notes.py):

- `jobs.json`: the 44 pieces at the base, each commit with the pieces it
  changes, and, for the commits of PS-chopin-25-02, EmmettDD/bmh, and
  SorF/O2/sor_op2_2 before their update, the state with the update
  applied: convert-ly 2.26.0 as the build does (`convert-only.sh`), the
  hand edits of the update (`patches/post-*.diff`, `diff -w` from the
  converted parent of the update to the update), and `nix fmt`.  Applied
  to the parent of each update, this gives the update byte for byte.
- `classify.py`: digits whose centre lies outside the staff count when
  they touch its lines, and ties may touch their own note heads.

Work in progress.
