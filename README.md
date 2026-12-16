<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: the 70 hymns of hymnproject at each commit of pull request #1177, engraved with LilyPond 2.26.0

Pull request #1177 of MutopiaProject/MutopiaProject has two commits for
the hymnproject collection, kept here as patches on master 37e804ce2 in
`mutopia-hymn-tempo/patches/`:

1. 64c1f2225 removes `between-system-space = 1\mm` from the `\layout`
   block of the 69 pieces that declare `\version "2.10.10"`.
2. 7554d1b98 corrects `tempWholesPerMinute` to `tempoWholesPerMinute` in
   those 69 and sets the tempo to 70 quarter notes a minute,
   `(ly:make-moment 70/4)`, in the empty `\midi` block of
   Traditional/greensleeves.

`.github/workflows/mutopia-hymn-tempo.yml` checks out the tooling of
`collection-pages` (#1176) at 3dafb2dd1, applies none, the first, or both
patches, runs `make check-pieces` on the 70 pieces of
`mutopia-hymn-tempo/hymns.txt`, and compares the MIDI tempo of each piece
with `mutopia-hymn-tempo/midi-tempo.py`, which reads the `Q:` field of the
ABC source kept in comments at the end of each file and the tempo the
`\midi` block sets.

## Runners

`ubuntu-latest` for every job.

## Outcome

Run 49709472339, with the patches above.  Run 49708275362, with
`(ly:make-moment 70 4)` in greensleeves and the tooling at 0995ba90c, had
the same table and no Fontconfig message.


| Job      | Patches | Engraved | Warnings                | MIDI tempo as in the `Q:` field |
| -------- | ------- | -------- | ----------------------- | ------------------------------- |
| master   | none    | 1 of 70  | 1 in each failed piece  | 0 of 70                         |
| commit-1 | first   | 70 of 70 | 2 in each of the 69     | 7 of 70, the ones set to 60     |
| head     | both    | 70 of 70 | none                    | 70 of 70                        |

- On master, the 69 fail with `Unbound variable: staff-space`; only
  greensleeves engraves, and its MIDI files play at 60 instead of 70.
- At commit-1, each of the 69 warns twice that the property
  `tempWholesPerMinute` does not exist, and every MIDI file plays at 60.
- At head, no piece warns.  The only messages left are convert-ly's `Not
  smart enough to convert minimum-Y-extent`, once in each of the 69, and
  the runner's `Fontconfig error: No writable cache directories` in 3 logs.

The master and commit-1 jobs fail on these results; the head job passes.
