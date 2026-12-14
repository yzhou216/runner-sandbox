<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: header values that are not text, markup text, and reproducible PDFs on the header-text branch

The workflow `mutopia-header-text.yml` engraves the 169 pieces in
`pieces.txt` with `make catalog` in `nix develop`, from a checkout of the
`header-text` branch of yzhou216/MutopiaProject, one revision per job.
`pieces.txt` lists the 167 pieces whose metadata in an earlier full build
held a header value with `#<`, a markup or music that LilyPond printed with
display, and BachJS/BWV776 and MozartWA/KV397/Fantasia.  A fifth job runs
`nix flake check` at the head.  All jobs ran on `ubuntu-latest`.

## Run 49246705793: values that are not text left out

Revisions: base aaf5240bd (`contributing`); fix ff5be08d0, which leaves
header values that are not text out of the metadata; head 3c88ef4b3, two
simplifications on top, built twice.  The workflow is at 38e5eec.

The run succeeded and all 169 pieces engraved at every revision.  Compared
without `seconds`:

- base to fix: 172 values in 167 pieces left out, all of them values with
  `#<` (subtitle 87, opus 57, metre 13, lyricist 11, arranger 4), and no
  other field changed.  The 10 pieces under ftp/CzernyC/O840 lose `metre`,
  the music `{ \tempo 4 = 140 }` with the path of the scratch directory.
  The number `date = 1782` of MozartWA/KV397/Fantasia stays.
- fix to head: only `sizes` differ.
- head to head-again: only `sizes` differ, the A4 or letter PDF of 13
  pieces by 1 to 8 bytes; CzernyC/O840 is identical.
- `nix flake check` passed.

## Run 49249895677: markup text and reproducible PDFs

Revisions: text-only 3c88ef4b3; markup c2f972ed8, which writes the text of
markups with `markup->string`; head 2f755f065, which runs LilyPond with
`-drandom-seed=1`, `SOURCE_DATE_EPOCH`, and a `TMPDIR` of its own and sets
the time of zipped files, built twice.  The workflow is at cc7fff7; each
job also keeps the SHA-256 of every file under `dist/ftp`.

The run succeeded and all 169 pieces engraved at every revision:

- text-only to markup: 160 values added (subtitle 87, opus 57, lyricist 9,
  arranger 4, metre 3), no other metadata changed.  The 2 lyricist
  markups of Traditional/no11Noring and Traditional/no2Bruralaat hold only
  a `\score` and give no text.  The Czerny `metre` stays out.
- head to head-again: all 844 files under `dist/ftp` have the same
  SHA-256, `catalog.json` is identical, and the metadata is identical
  without `seconds`.
- Before 2f755f065, the `/ID` of each PDF differed between builds, and
  Ghostscript writes it as hex or as a literal string, whichever is
  shorter, so sizes changed too.  At 2f755f065, the PDFs of all 6 pieces
  in `KEEP` have the same `/ID`, 456AE6A70B41A5E5973F1A1DCD972D72.
- `nix flake check` passed.
