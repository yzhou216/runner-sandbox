<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: second fresh review of pull request 1218 (catalog-keys) at 5fa3f06f7, three pieces engraved at each commit and its parent, awk program on macOS, scratch pieces end to end

Pull request: <https://github.com/MutopiaProject/MutopiaProject/pull/1218>,
head 5fa3f06f7b7c392a904b76f57d8ed23f39b15d48 on master d3de81b29.

Runners: ubuntu-latest (LilyPond 2.26.0 of the flake of each commit) and
macos-latest (macOS 26.7.3, awk version 20200816).

`mutopia-review-1218b/` holds `states.json`, the measuring and comparing
scripts taken from `mutopia/2026-12-24-review-1180`, `prog.awk` (the awk
program of the check), `corpus.sh` and `expected.out` (its test files and
the gawk output), and `e2e.sh` (scratch pieces under ftp/ZTest).

## Runs

- 51566570654 <https://github.com/yzhou216/runner-sandbox/actions/runs/51566570654>:
  all jobs succeeded.

## Outcome

- Mozart-Concerto, there-is-sweet-music, and adeste: the PDFs (A4 and
  letter) and MIDI files are byte for byte the same at each commit, its
  parent, and the head; status ok; contacts 262, 82, 20 and warnings
  unchanged.  Only the published source of Elgar-A2.ly changes.
- macOS awk 20200816 gives the gawk output on all 31 test files.
- e2e: unknown keys fail in a piece that sets composer, in a nested
  file name with spaces, through a symbolic link, with CRLF, and when
  empty; a #"KEY" piece is engraved again when the catalog gains the key
  with the list-pieces.sh of the head, and not with that of master; a
  catalog that Guile cannot read stops make at ftp/ftp.mk:29.
