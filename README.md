<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: the 70 pieces with auto-beam settings engrave with LilyPond 2.26 once the settings are deleted (70 of 70, MIDI notes unchanged), for MutopiaProject#1190

The 70 pieces of `mutopia-auto-beam/pieces.txt` call
`override-auto-beam-setting` or `revert-auto-beam-setting`, or set
`autoBeamSettings`, which LilyPond removed in 2.13.4, so that none of them
engraves on master.  This session engraved the branch of
<https://github.com/MutopiaProject/MutopiaProject/pull/1190> and earlier
versions of it.

## Workflow

`.github/workflows/mutopia-auto-beam.yml` has three jobs:

- `old` engraves the published editions with LilyPond 2.8.8, 2.10.33 and
  2.12.3, and prints the end of each beam (`beamdump-old.ly`).
- `new` takes the pieces from the commit in `mutopia-auto-beam/commit.txt`,
  engraves them with LilyPond 2.26.0 and the build scripts of the stack
  #1174, #1172 and #1176 at a4f174ed9 with `entries.diff`, which #1172 now
  has, checks the glyphs, prints the beams, and compares the notes of each
  MIDI file with the published one (`midi-compare.sh`, `midi-notes.py`).
  Its step "Engrave the pieces" fails because contrapunctusXVI and
  contrapunctusXVII write no PDF from their entry files; the next step
  engraves them.
- `compare` compares the beams of `old` and `new`.

The beam comparison served an earlier version of the branch, which
translated the settings to LilyPond 2.26 by hand.  The final branch deletes
them, so that LilyPond's default beaming applies.

## Runners

`ubuntu-latest` for every job, with Nix.

## Runs

- 49282686134 to 49331291532: the workflow itself, and a baseline with the
  settings deleted by the triage (57 of 70 engraved).
- 49390546892 to 49483542209: the settings translated by hand; 70 of 70 in
  49483542209, the reference for the MIDI notes.
- 49487206483: the settings deleted, at 8fbc8d8e1; 70 of 70.
- 49534059538: the final tree, at 87f03ac14, the same tree as the head
  c19dd23ea of #1190: 70 of 70 engraved, no missing glyph, and the notes of
  all 160 MIDI files the same as in 49483542209.  64 of the 134 published
  MIDI files have the same notes; #1190 describes the differences.
