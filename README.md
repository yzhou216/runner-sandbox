<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: why 69 hymns of hymnproject fail to engrave, and the edit that fixes them

The workflow `mutopia-hymn-engraving.yml` checks out yzhou216/MutopiaProject
at 10ddb229d (`collection-pages`) and runs `make check-pieces` in
`nix develop` (LilyPond 2.26.0) on the 69 pieces of the hymnproject
collection listed in `mutopia-hymn-engraving/hymns.txt`, all typeset by
Steve Dunlop from one template and declaring `\version "2.10.10"`.  The
first run also engraved the 20 pieces of `mutopia-hymn-engraving/sample.txt`,
which declare versions from 2.4.6 to 2.26.0.

## Cause

Every one of the 69 sets the paper variable `between-system-space = 1\mm`
in the `\layout` block of its score.  The convert-ly rule of 2.13.10
rewrites it as

    obsolete-between-system-space = 1\mm  system-system-spacing.basic-distance = #(/ obsolete-between-system-space staff-space)  score-system-spacing.basic-distance = #(/ obsolete-between-system-space staff-space)

and `staff-space` is bound in a `\paper` block but not in a `\layout`
block, so LilyPond fails with `Unbound variable: staff-space` twice in each
piece.  convert-ly itself succeeds on all 69.  The engraving script runs
convert-ly and LilyPond as intended.

## Runners

`ubuntu-latest` for every job.

## Outcome

- Run 49252216517: 0 of the 69 hymns engraved, each log with two
  `Unbound variable: staff-space` errors; 20 of the 20 sample pieces
  engraved.
- Run 49252940504, a matrix over edits made only in the checkout of the
  runner:
  - none: 0 of 69 engraved, the same errors.
  - delete, `sed --in-place --regexp-extended
    '/^[[:space:]]*between-system-space = 1\\mm$/d'` on the 2.10.10
    sources (69 files, one line each): 69 of 69 engraved, converted from
    2.10.10 by the build.
  - update, `convert-ly --edit` to 2.26.0 and then
    `sed --in-place --regexp-extended '/^[[:space:]]*obsolete-between-system-space = /d'`:
    69 of 69 engraved without conversion.
- With either edit, each piece keeps two warnings, `the property
  'tempWholesPerMinute' does not exist`, from a misspelling of
  `tempoWholesPerMinute` in the `\midi` block of the template.
