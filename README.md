<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1218 (catalog-keys) at 1547ed0e8: engravings of the three pieces per commit, scratch pieces for the check, and the macOS awk

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1218>,
d3de81b29..1547ed0e8 (81ae0a181, 41ae3c15d, b8cb8e8c6, 1547ed0e8).

Files: `mutopia-review-1218i/engrave.sh` (run in the dev shell of the
project), `mutopia-review-1218i/cases/*.ly` (inputs of the awk program,
under `0BSD OR CC0-1.0`; they carry no header since a header line would
change what they test), and `mutopia-review-1218i/check.awk`, the awk
program of the check, lines 361 to 402 of `build-aux/engrave-piece.sh` of
MutopiaProject at 1547ed0e8, under that project's terms.

## Runs

- 51702462220 (workflow `mutopia review 1218i`, commit 65ee0be), all
  jobs succeeded:
  - `engrave` (ubuntu-latest, LilyPond 2.26.0 of the flake at each
    commit): the three pieces engrave with status ok at d3de81b29,
    81ae0a181, 41ae3c15d, b8cb8e8c6, and 1547ed0e8.  PDFs (A4 and
    letter), MIDI files, and previews are byte-identical at every step and
    from d3de81b29 to 1547ed0e8; the source archive changes only in
    ElgarE (the removed `\header` block of `Elgar-A2.ly`, which also held
    `lastupdated = "2006-01-30"`), and the metadata only in its source
    size.  Logs are the same apart from temporary paths.
  - Scratch pieces with the head script: `mutopiacomposer` and
    `= "NoSuchKeyE"` on separate lines passes with status ok in a piece
    that sets `composer` (metadata header has
    `(mutopiacomposer . "NoSuchKeyE")`), and fails after LilyPond in a
    piece that does not; `mutopiacomposer %{ c %} = #"NoSuchKeyA"` fails
    before LilyPond; the same with `#"BachJS"` passes.
  - `awk` (macos-latest, macOS 26.7.3, `awk version 20200816`, and
    ubuntu-latest): the same output on every case file.
- Locally (no LilyPond): the awk program gives the same output with gawk,
  `gawk --posix`, mawk, BusyBox awk, nawk 20261106, and BWK awk built at
  9804285 (20200816), on 34 case files and on all 17460 LilyPond files
  under `ftp/` at 1547ed0e8 in the C and C.UTF-8 locales.
  `list-pieces.sh` of the head does not record the key of
  `mutopiacomposer %{ c %} = #"NoSuchKeyA"`, so its stamp stays the same
  when the catalog gains the key.

## Outcome

Code right on every case.  Two comment and message findings: an
assignment whose `=` is on the line after `mutopiacomposer` is missed
though the message, comment, and description say it is read; and the
stamp misses a key that the check reads when a block comment is inside
the assignment.
