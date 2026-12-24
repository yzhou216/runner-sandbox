<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of pull request 1218 (catalog-keys) at 807f8d30b, commit by commit, with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1218>,
commits d3de81b29..807f8d30b, on `ubuntu-latest` and `macos-latest`.
The workflow `mutopia-review-1218f.yml` says what each job does.

## Runs

- 51596436687 (`mutopia-review-1218f.yml`, commit 7cd119a), all on
  `ubuntu-latest` but `awk-macos`:
  - `engrave` built MozartWA/KV299/Mozart-Concerto,
    ElgarE/there-is-sweet-music, WadeJF/adeste, and
    BachJS/BWV776/bach-invention-05 at master d3de81b29, 81ae0a181,
    41ae3c15d, b8cb8e8c6, and 807f8d30b (b8cb8e8c6 with
    `807f8d30b.diff`, tree 43828549 checked).  All four engrave with
    status ok at each commit; warnings 44, 0, 0, 4 throughout.
  - `compare`: every A4 and letter PDF archive, MIDI archive, and
    preview is byte for byte the same at every commit.  Only the
    published sources of there-is-sweet-music (Elgar-A2.ly, at
    41ae3c15d) differ.  The metadata differs only in `seconds` and the
    size of that archive; the logs only in temporary paths.
  - `checktree` ran the engraving script of 807f8d30b, cut off after
    the key check, on all 2134 pieces: no unknown key at the head.
    With the same script on master, only ElgarE/there-is-sweet-music,
    MozartWA/KV299/Mozart-Concerto (two keys), and WadeJF/adeste fail
    the check.
  - `edge`: the scratch pieces of `edge.sh` fail and pass as the
    description of the pull request says; a broken
    catalog/composers.scm stops the script with exit status 1 and no
    metadata.  Its awk step failed on a multi-output store path, so
    the awks of Linux ran locally instead: gawk 5.4.1, `gawk --posix`,
    mawk 1.3.4 20240819, BusyBox 1.37.0, and nawk 20261106 give the
    same output.
  - `awk-macos`: macOS 26.7.3, `/usr/bin/awk` version 20200816, gives
    the same output as gawk; the job failed afterwards on a missing
    output directory for `tee`.
