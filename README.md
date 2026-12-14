<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: the 69 failing hymns of hymnproject and BeethovenLv/O27/moonlight, diagnosed and fixed in the pieces

The 69 pieces of the hymnproject collection in
`mutopia-hymn-engraving/hymns.txt`, typeset by Steve Dunlop from one
template and declaring `\version "2.10.10"`, fail to engrave with the new
build of yzhou216/MutopiaProject and MutopiaProject/MutopiaProject, which
converts a piece of an older series with convert-ly and engraves it with
LilyPond 2.26.0.

## Cause

Every one of the 69 sets the paper variable `between-system-space = 1\mm`
in the `\layout` block of its score.  The convert-ly rule of 2.13.10
rewrites it as

    obsolete-between-system-space = 1\mm  system-system-spacing.basic-distance = #(/ obsolete-between-system-space staff-space)  score-system-spacing.basic-distance = #(/ obsolete-between-system-space staff-space)

and `staff-space` is bound in a `\paper` block but not in a `\layout`
block, so LilyPond fails with `Unbound variable: staff-space` twice in each
piece.  The build tooling runs convert-ly and LilyPond as intended.  The
template also misspells `tempoWholesPerMinute` as `tempWholesPerMinute` in
its `\midi` block, which LilyPond warns of and ignores.

## Runners

`ubuntu-latest` for every job.

## Outcome

Runs 49252216517 and 49252940504 use the tooling and files of
`collection-pages` of the fork at 10ddb229d, with the edits made only on
the runner:

- 0 of the 69 hymns engraved, each log with two `Unbound variable:
  staff-space` errors; 20 of the 20 pieces of
  `mutopia-hymn-engraving/sample.txt`, declaring 2.4.6 to 2.26.0, engraved.
- Without the `between-system-space = 1\mm` line, 69 of 69 engraved, and
  69 of 69 after `convert-ly --edit` and deleting the
  `obsolete-between-system-space` line that it writes.

Runs 49254870242 and 49255551903 use the tooling of `collection-pages` of
MutopiaProject/MutopiaProject at 05f5ec1b7 and the files of the 69 hymns
and of BeethovenLv/O27/moonlight from the `treewide/hymn-layout-spacing`
branch of the fork, which master and `collection-pages` share at that
point.  Run 49255551903:

| files                    | hymns engraved | MIDI tempo as in the source |
| ------------------------ | -------------- | --------------------------- |
| master                   | 0 of 69        | no MIDI                     |
| 880dac4d6 (commit 1)     | 69 of 69       | 7 of 69, the rest at 60     |
| d42dc39b5 (commit 2)     | 69 of 69       | 69 of 69                    |

At commit 1 each hymn has two `tempWholesPerMinute` warnings; at commit 2
it has none, and the only message left is convert-ly's `Not smart enough
to convert minimum-Y-extent`.  `WadeJF/adeste_fideles`, for example, asks
for 55 quarter notes a minute; its MIDI file has a tempo of 60 at commit 1
and 55 at commit 2.  `mutopia-hymn-engraving/midi-tempo.py` reads the
tempo events of the MIDI files.

BeethovenLv/O27/moonlight fails at every commit.  The job
moonlight-entries of run 49255551903 engraves each of its six files on its
own with `mutopia-hymn-engraving/moonlight-entries.sh`:

- `moonlight1-a4.ly` and `moonlight1-let.ly` fail with `Unbound variable:
  override-auto-beam-setting` at lines 157 to 159, which convert-ly cannot
  convert, and engrave without those three lines.
- `moonlight2-a4.ly` and `moonlight2-let.ly` engrave.
- `moonlight3-a4.ly` and `moonlight3-let.ly` fail with `Unbound variable:
  staff-space` from `between-system-padding = #0.1` and
  `between-system-space = #0.1` in `\layout`, and engrave without those two
  lines.

The build stops at the first file that fails, `moonlight1-a4.ly`, so
removing the spacing lines of `moonlight3` alone does not make the piece
engrave (run 49254870242).
