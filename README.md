<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject pull request 1182 at dad657cc8 with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1182>,
branch treewide/other-1 at dad657cc8e78278aa457a7d5db2064894786380c on
treewide/syntax at e5db2bfbf97903549c163cb20b9ecb3856cc55f7, 64 commits.
All jobs run on ubuntu-latest (GNU/Linux amd64) in the Nix dev shell of the
project, with LilyPond 2.26.0.

## Runs

- 51474973703
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51474973703>
  (mutopia-review-1182n): engraves the base, every commit of the pull request
  that touches a piece, and 27 variants, 105 states in all, in A4 and Letter.
  For each state it measures pages, systems, staff gaps, ink contacts, and
  MIDI note events, and compares each commit with its parent.  It also
  reproduces the update commits with convert-ly 2.26.0 and nix fmt, and checks
  nix fmt at every commit.  Success.
- 51481158403
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51481158403>
  (mutopia-review-1182o): crops and text spans from the PDFs of run
  51474973703; its Bach-Duet3 variants named the pieces with an extra `ftp/`
  and did not engrave.
- 51481492977
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51481492977>
  (mutopia-review-1182o): Bach-Duet3 without the `\noBreak` of line 46
  (duet-nb) and without every `\break` and `\noBreak` (duet-all).  Success.
- 51481923554
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51481923554>
  (mutopia-review-1182o): page 8 of the A4 violin part of BWV1041 at
  69572240a and at 55132472e.  Success.

## Outcome

Not ready.  At dad657cc8 Bach-Duet3 has an over-full system on page 2 in
both paper sizes, from the `\noBreak` at Bach-Duet3.ly:46, which the
description does not list; duet-nb ends it with the same MIDI notes and no
warnings.  The "cresc. poco a poco" of strings.notesA.ily:470 and 803 of
Sym9 runs past the right edge of the page in three string parts.  The
Collisions section of the description misses most of the contacts measured at
head, and several commit messages state effects that occur only at later
commits or at head.
