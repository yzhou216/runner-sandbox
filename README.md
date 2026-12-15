<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: the 49 pieces of the convert-ly gaps engrave with LilyPond 2.26 (48 with the stack tooling, JPSFotF with the entries patch), 26 with the same MIDI notes as published

Engraving of the 49 pieces of the convert-ly-gaps workstream of
MutopiaProject/MutopiaProject (`mutopia-convert-ly-gaps/pieces.txt`) with
LilyPond 2.26.0 on `ubuntu-latest`, for the pull request
<https://github.com/MutopiaProject/MutopiaProject/pull/1186> (branch
`treewide/convert-ly-gaps`).  The workflow
`.github/workflows/mutopia-convert-ly-gaps.yml` checks out the tooling of
`collection-pages`, applies the changes of the branch to the `ftp/` files
of the pieces as `mutopia-convert-ly-gaps/patches/head.diff`, runs
`make check-pieces check-glyphs`, and compares the notes of the MIDI files
with those that mutopiaproject.org publishes (`compare-midi.sh`,
`midi-notes.py`, `midi-classify.py`, `midi-tracks.py`).  The job head also
runs `convert-check.sh`, which converts each changed file as the build does
and lists the added lines that convert-ly changes; those it lists in the
last runs are `\version` lines and conversions such as `\times` to
`\tuplet`, as expected.

## Jobs

- head: the 49 pieces, tooling at a4f174ed9.
- head-entries: SousaJP/JPSFotF with `patches/entries.diff` of the tooling,
  from `mutopia/2026-12-14-failure-triage` (PR 1172), which takes its parts
  as entries.
- kv525 and kv525-before: MozartWA/KV525/eine-kleine-nachtmusik-mvt1 with
  the tooling at 57c1372de and the `scores` file of `treewide/entries`
  (PR 1183), with and without the commit that names the part books.
- dvorak-all: DvorakA/O70/DvorakSYMPH7 with `patches/all-entries.diff`,
  which engraves the entries after a failed one, to show the errors of
  every part in one run.

## Runs

| Run | Files | Outcome |
|---|---|---|
| 49331193715 | master, branch | master 0 of 49 engraved; branch 47 of 49 |
| 49391940184 | branch, JPSFotF with entries | 47 of 49; JPSFotF engraves with entries.diff |
| 49394769875 | branch, Dvorak all entries | 48 of 49; every Dvorak entry engraves |
| 49397766938 | branch, KV525 before and after | KV525 score `-4.pdf` before, `eine-kleine-nachtmusik-mvt1.pdf` after, same MIDI |
| 49443530572 | cancelled | three pieces of another agent, dropped |
| 49444997701 | branch at 5e0404ac3 | 48 of 49, JPSFotF with entries, KV525 with scores; check-glyphs passes; 26 of 49 same MIDI notes |
| 49487706177 | branch after the removal of appearance code | 48 of 49, JPSFotF with entries, KV525 with scores; check-glyphs passes; MIDI notes of all 247 files the same as in 49444997701 |
| 49534141640 | vanduyse4 at c784743ea | engraves without the unterminated crescendo warnings; MIDI notes the same as in 49444997701 |

Each failing step of the last run is a comparison step that reports MIDI
differences, which the pull request explains, or the make step, which
fails on SousaJP/JPSFotF until the tooling takes its parts as entries.

The last commit of the workflow engraves only DuyseFv/vanduyse4
(`vanduyse4.txt`); restore the three jobs of the commit before it to
engrave every piece again.

The branch was then rewritten so that each file changes in one commit;
its head c1293b0b5 has the same tree as c784743ea, which run 49534141640
engraved for vanduyse4 and run 49487706177 for the rest.
