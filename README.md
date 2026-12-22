<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: census of the LilyPond messages of every piece at master e47a25fe0, from the shards of Pages run 51040308238

Nothing is engraved here.  `.github/workflows/mutopia-warning-census.yml`
downloads the 16 `shard-*` artifacts of
MutopiaProject/MutopiaProject Pages run 51040308238 (master e47a25fe0,
LilyPond 2.26.0), extracts `build/logs` and `build/meta`, and runs
`mutopia-census/census.py`, which writes `pieces.tsv`, `messages.tsv`,
`failed.tsv`, `summary.txt`, and `logs-meta.tar.gz` to the `census`
artifact.

Runner: `ubuntu-latest`.  Run 51101281471 succeeded.

## Outcome

- 2130 pieces: 313 failed, 1817 engraved, 502 of them with warnings
  (8317 warning lines), 64 with compressed pages, 35 with programming
  errors.  2116 pieces were converted with convert-ly at build time.
- Every failed piece has files in the diff of MutopiaProject#1221 against
  master, the top of stack 1224.
- 310 engraved pieces with warnings have no file in the stack, #1201, or
  #1206.  Their warnings: 116 pieces set properties that 2.26 lacks
  (`forced-distance`, `number-visibility`, `beatLength`, ...), 82 have
  bar check, tie, slur, or time signature warnings, 44 compressed pages,
  32 margins that do not fit, 10 a `\change Staff` that the MIDI score
  cannot follow, 5 `Span_dynamic_performer`, 2 the MIDI instrument
  `violincello`.
- `BachJS/BWV903/bwv903fan`: convert-ly 2.26.0 turns
  `\set Score.beatLength = #(ly:make-moment 6 32)` into
  `\set Score.beatLength = \musicLength 32*6`, which sets the default
  duration of the notes after it, and the bar check of bar 54 fails at
  3/8 in each run of LilyPond.
- `check.yml` of the project: in the last 100 failed runs, the
  `macos-latest` job was cancelled about 90 times with "The job was not
  acquired by Runner of type hosted even after multiple attempts".
