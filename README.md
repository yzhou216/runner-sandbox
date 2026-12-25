<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject #1218 review 1218o: mutopiacomposer check on macOS awk and scratch pieces

Review of MutopiaProject #1218 (`catalog-keys`) at c47e99137 on master
6cf8b654c.

Run 51730136888
<https://github.com/yzhou216/runner-sandbox/actions/runs/51730136888>,
success:

- `awk` (macos-latest, macOS 26.7.3, `awk version 20200816`, and
  ubuntu-latest, GNU Awk 5.3.2): the awk program of the check at
  c47e99137, `review/check.awk`, over the 31 case files in
  `review/cases`, gives `review/expected.txt`, the output of gawk,
  `gawk --posix`, mawk, BusyBox awk, and BWK awk 20261106 locally.
- `engrave` (ubuntu-latest, LilyPond 2.26.0 of the flake), with
  `review/engrave-test.sh` at c47e99137 and at 6cf8b654c:
  - head: an unknown key fails before LilyPond runs in a piece that sets
    `composer` (A) and in one that takes the name from the catalog (B);
    a known `#"BachJS"` passes with `composer` (C), fails on the rule of
    the published source without it (D), and passes with a second file
    that has `mutopiacomposer = "BachJS"`, whose published copy has
    `composer = "J. S. Bach"`, while the `#"KEY"` file keeps its line
    (E); an unknown key after a `%` in a string passes (F); a broken
    `catalog/composers.scm` stops the script with status 1 and no
    metadata (G).
  - master: A passes; B fails after LilyPond runs; G engraves.
