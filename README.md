<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: removal of the paper size settings (MutopiaProject#1201), engraved before and after with the build of #1172 and LilyPond 2.26.0

Engraving on `ubuntu-latest` of the 178 pieces that
[MutopiaProject/MutopiaProject#1201](https://github.com/MutopiaProject/MutopiaProject/pull/1201)
(`treewide/paper-size`, 1b869fd2a on master at f0ea24846) changes, before
and after its three commits, with the build of #1172 (`llm/typesetters` at
bd7b5b555, `make SHARD=K/4 pieces`).

`mutopia-paper-size/tree/` holds the build and the 178 pieces as on master
with the open pull requests 1178, 1180 to 1183, 1185, 1186, and 1188 to 1191
merged at their heads of 2026-12-17, so that 176 of them engrave, and
without the dangling `Makefile` links of three pieces.
`mutopia-paper-size/patches/0001-paper-size.patch` makes the changes of the
branch again on that tree: the same script, renames, and edits, checked
against the branch on the 128 changed files that no merged pull request
touches.  `compare.sh` compares the status of each piece, the page size,
rotation, and orientation of the music of every PDF, the MIDI files, and
the warnings.

## Runs

- [49958038819](https://github.com/yzhou216/runner-sandbox/actions/runs/49958038819):
  master alone, the first two commits.  100 pieces engrave in both trees;
  the PDFs after are right.
- [49960239292](https://github.com/yzhou216/runner-sandbox/actions/runs/49960239292):
  with the pull requests merged at stale heads.  BachJS/BWV646/Womut fails
  after: LilyPond crashes with `system-count = 8` on a portrait page.  This
  led to the third commit.
- [49965772907](https://github.com/yzhou216/runner-sandbox/actions/runs/49965772907):
  current heads, third commit removing 7 system counts.
  BachJS/BWV639/Ich_ruf_zu_dir2 fails after on an assertion in page breaking
  without its system count, so the branch keeps it.
- [49969565182](https://github.com/yzhou216/runner-sandbox/actions/runs/49969565182):
  the final branch.  176 pieces engrave in both trees, none changes status;
  BuxtehudeD/Wv4/BuxWV4_AllesWasIhrTut and HandelGF/HWV17/giulio-cesare fail
  in both.  All 568 PDFs after have A4 or letter pages with upright music,
  against 456 problems in 158 pieces before.  Each of the 1084 MIDI files
  after equals one from before.  The warning count changes in 34 pieces.
