<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1218 (catalog-keys) review at 3e610b4e9: catalog key check

Run 51646195988 (all 16 jobs succeeded), workflow
`.github/workflows/mutopia-review-1218g.yml`, scripts in `review/`.

- awk (ubuntu-latest 26.04, macos-latest 26.7.3): the awk program of
  engrave-piece.sh at 3e610b4e9 over `review/cases` gives the same output as
  gawk with gawk, `gawk --posix`, mawk 1.3.4 20260129, BusyBox awk,
  original-awk 20250804, and macOS `/usr/bin/awk` 20200816; empty KEYS
  makes every key unknown in each.
- tree (6 shards each): engrave-piece.sh of 3e610b4e9 cut after the check,
  after convert-ly, on all 2134 pieces.  Head tree: no key rejected (36
  pieces fail for other reasons, the same as on master).  Master tree:
  only MozartWA/KV299/Mozart-Concerto ("Mozart W.A.", "W. A. Mozart
  (1756-1791) "), WadeJF/adeste ("J. F. Wade"), and
  ElgarE/there-is-sweet-music ("Edward Elgar (1857-1934)") fail on keys.
- engrave: the three pieces at d3de81b29, 81ae0a181, 41ae3c15d, b8cb8e8c6,
  3e610b4e9 with each commit's own script, LilyPond 2.26.0, A4 and letter:
  PDFs, MIDI, previews byte-identical at every step; warnings 44/0/0
  unchanged; only the source zip of Elgar changes at 41ae3c15d (Elgar-A2.ly).
- fail: scratch pieces at 3e610b4e9.  Unknown keys (with and without
  composer, `#"KEY"`, two on a line, after a multi-line block comment, in an
  included .ily) fail with status failed, one log line, earlier OUTDIR and
  LYDIR removed, exit 0.  Known `#"KEY"` without composer fails on the
  published-source rule.  Broken catalog/composers.scm: exit 1, earlier
  META and OUTDIR left as they were, log emptied.
