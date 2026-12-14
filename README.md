<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: metadata of pieces with header values that are not text, before and after header-text

The workflow `mutopia-header-text.yml` engraves the 169 pieces in
`pieces.txt` with `make catalog` in `nix develop`, from a checkout of
yzhou216/MutopiaProject at four revisions:

- base: aaf5240bd, the `contributing` branch
- fix: ff5be08d0, `build-aux: leave header values that are not text out
  of the metadata`
- head and head-again: 3c88ef4b3, the `header-text` branch, which adds two
  commits that simplify `build-aux/engrave-piece.sh` without changing its
  output

`pieces.txt` lists the 167 pieces whose metadata in an earlier full build
held a header value with `#<`, a markup or music that LilyPond printed with
display, and BachJS/BWV776 and MozartWA/KV397/Fantasia.  Each job uploads
`build/meta`, `build/logs`, and `build/catalog.json`.  A fifth job runs
`nix flake check` at 3c88ef4b3.

## Runners

`ubuntu-latest` for all 5 jobs.

## Outcome

Run 49246705793 succeeded.  All 169 pieces engraved at every revision.
Compared without `seconds`:

- base to fix: 172 values in 167 pieces left out, all of them values with
  `#<` (subtitle 87, opus 57, metre 13, lyricist 11, arranger 4), and no
  other field changed.  The 10 pieces under ftp/CzernyC/O840 lose `metre`,
  the music `{ \tempo 4 = 140 }` with the path of the scratch directory.
  The number `date = 1782` of MozartWA/KV397/Fantasia stays.
- fix to head: only `sizes` differ.
- head to head-again: only `sizes` differ, the A4 or letter PDF of 13
  pieces by 1 to 8 bytes; CzernyC/O840 is identical.  `catalog.json`
  differs only in `sizes`.
- No metadata of fix, head, or head-again holds `#<` or a scratch path.
- `nix flake check` passed.

The PDFs of some pieces are not the same size on every build, which the
header-text branch does not change.
