<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: pull request 1186 rewritten, 93 commits for 49 pieces, with LilyPond 2.26.0: one pair of builds per commit that changes layout code, the final build against the base, the published MIDI, and the review run, and make check under strict-ci in the C locale

Pull request 1186
<https://github.com/MutopiaProject/MutopiaProject/pull/1186>, branch
`treewide/convert-ly-gaps` of MutopiaProject/MutopiaProject, fixes the 49
pieces that LilyPond 2.26.0 fails to engrave after convert-ly.  This
session tests the rewrite of the branch after its first review.  The
commits of the branch are in `mutopia-fix-1186b/series.bundle`, branch
`series1186`; `mutopia-fix-1186b/base.txt` holds the commit of
`treewide/entries` below it, and `mutopia-fix-1186b/head.txt` its head.
`mutopia-fix-1186b/tree.sh` checks out the base or the head.  Every job
runs on `ubuntu-latest` with Nix from `cachix/install-nix-action`, in
`nix develop` of the checkout, with the `lilypond` wrapper of
`mutopia-fix-1186b/wrap.sh`, which writes the arguments of each run to
the log of the piece.

- `.github/workflows/mutopia-fix-1186b-pairs.yml` runs one job per line
  of `mutopia-fix-1186b/pairs.tsv`, a commit of the series that changes
  layout code, and the pieces it changes.  `mutopia-fix-1186b/pair.sh`
  engraves the pieces on two sides, with point-and-click on: in mode
  `parent` the parent of the commit and the commit; in mode `revert` the
  head with the commit reverted and the head, for a piece that does not
  engrave before a later commit; in mode `patch` the head with
  `mutopia-fix-1186b/patches/NAME.patch`, which undoes the commit in the
  syntax of the head, and the head.  `mutopia-fix-1186b/pairdiff.py`
  compares the page counts and the pages rendered at 50 dpi, the MIDI
  note events, and the warnings of the two sides;
  `mutopia-fix-1186b/collide.py` lists the glyphs and lines whose ink
  overlaps by 0.15 square points or more on the pages that differ, with
  the source lines of the two objects; `mutopia-fix-1186b/gaps.py` and
  `mutopia-fix-1186b/overfull.py` measure the staff gaps and the ink
  outside the page.
- `.github/workflows/mutopia-fix-1186b.yml` engraves groups of pieces at
  the head, once as they are (`plain`) and once with point-and-click
  (`pnc`, `mutopia-fix-1186b/pnc.sh`), with `make --keep-going pieces`,
  then `make check-pieces` and `make check-glyphs`.  Run 51325841688
  engraved the 49 pieces in three groups
  (`mutopia-fix-1186b/pieces-g1.txt` to `pieces-g3.txt`) and at the base
  (`base plain all`); run 51496295961 engraved group `pieces-g4.txt`,
  the two pieces whose files changed when the series dropped three
  commits.  The plain head jobs compare the notes of each MIDI file with
  the file that mutopiaproject.org publishes
  (`mutopia-fix-1186b/download-midi.sh`, `compare.py`, `midi-notes.py`)
  and with the MIDI of an earlier run: in 51325841688, run 50806902780
  of `mutopia/2026-12-21-review-1186a`, which engraved the head before
  the rewrite, c1293b0b5; in 51496295961, run 51325841688.  The head jobs measure the staff gaps and the
  margins of every PDF, and the scan job lists the contacts of every
  page of the pnc PDFs in 8 shards with `collide.py`, and the rotated
  pages of the landscape BachJS/BWV721/bwv721 with `rotscan.py`.
- `.github/workflows/mutopia-fix-1186b-strict.yml` puts the commits of
  strict-ci (#1221), the top of stack 1224, that lie above the head of
  the branch it contains (`mutopia-fix-1186b/strict.txt`) onto the head
  of the series, as a restack does, checks that the result differs from
  strict-ci only in the files of the series and that these are those of
  the series, and runs `make --keep-going check` on the 49 pieces with
  `LC_ALL=C`.

The branch `mutopia/2026-12-23-fix-1186b-collect` holds
`.github/workflows/mutopia-fix-1186b-collect.yml`, which downloads the
artifacts of the runs in `mutopia-fix-1186b-collect/runs.txt` inside
Actions, keeps the `logs` directory of each, and pushes them to that
branch under `results/`, so that they can be fetched with Git.

## Runs

| Run | Commit, files | Outcome |
|---|---|---|
| 51015829459 | aece526, pairs of d0c9a60f0 on 626a358fd, 25 pairs | 12 succeeded; 13 failed in the tooling: `awk -v` mangled subjects with backslashes, a side that failed left no `dist`, and the Dvořák, Rumores, and Nielsen sides before their fixes do not engrave |
| 51041191864 | e37575f, pairs of 5cfe5410e on 626a358fd, 23 pairs | 21 succeeded; dv-dls and dv-cover were cancelled at the 120-minute limit while scanning all 50 Dvořák PDFs |
| 51268813577 | 9b81175, pairs of d8549c4ed on 626a358fd, 59 pairs | all 59 succeeded; the MIDI note events are the same in every pair but eduardo-drums (8 drum notes only after), jpsfotf-update (16 cue notes only before, in 2 files), and the pairs that add files (dv-rename, fs3-split, jpsfotf-soprano) |
| 51268813644 | 9b81175, final build of d8549c4ed on 626a358fd | the 3 plain head jobs failed at the download of the review MIDI, to `review` outside the working directory `mutopia`; the other 12 jobs succeeded |
| 51268813669 | 9b81175, strict-ci aad495bf8 on d8549c4ed | succeeded |
| 51325841688 | 255177d, final build of 53700f5c9 on b667f9d23 | succeeded: at the head 49 of 49 engraved, check-pieces and check-glyphs pass in each group; at the base 49 of 49 fail, check-pieces fails |
| 51325841457 | 255177d, strict-ci f5149dc9d on 53700f5c9 | succeeded: 124 commits of strict-ci rebased onto 53700f5c9 as 6a6fded6c, no file outside the series differs, 49 of 49 engraved, `make check` passes |
| 51325841459 | 255177d, pairs | cancelled: the commit changed only the paths of the pairs workflow, and the rebase onto b667f9d23 changes no pair |
| 51444688369 | 53602ef on `mutopia/2026-12-23-fix-1186b-collect`, the logs of 51325841688, 51325841457, and 51268813577 | succeeded, committed as 2e3f76a |
| 51495753857 | e789bd2, pairs of 853506d6c on 3541cb1b8 | cancelled by the push of 2b3e04d, which added the pairs of 15-it-is-truly-meet and 17-communion-verse |
| 51495754002 | e789bd2, final build of 853506d6c on 3541cb1b8, group g4 | the engrave jobs succeeded; the scan failed, as `download-artifact` puts the one artifact that a pattern matches into the path itself |
| 51496049335 | 2b3e04d, pairs of 853506d6c on 3541cb1b8, 10 pairs | all 10 succeeded: arch-tsdown, arch-hphalfdown, ii12-hpoffsets, ii15-hpdown, ii15-dtdown, ii15-bracket, ii17-hpdown, and ii17-dtdown have the pages and contacts of 51268813577; ii12-keep (246 to 246) and arch-keep (12 to 12), in mode patch, have no contact on one side only |
| 51496295961 | b852e45, final build of 853506d6c on 3541cb1b8, group g4 | succeeded: both pieces engrave, check-pieces and check-glyphs pass, the MIDI notes are those of 51325841688, and the scan has the 3339 contacts of 51325841688 for the two pieces, at the same places |
| 51495753861 | e789bd2, strict-ci 547004955 on 730fc8ada | succeeded: 295 commits of strict-ci rebased onto 853506d6c as 45415d618 without conflicts, only the two files of the series that keep `\dtDown` and `\dtDownExtra` differ from strict-ci, 49 of 49 engraved, `make check` passes |

The branch was pushed to MutopiaProject as 53700f5c9 and restacked
there as 967d80c74 on `treewide/entries` at 0a1962df1, then as
730fc8ada on 3541cb1b8: the same 96 commits, with the tree of
53700f5c9 but for 19 files outside the 49 pieces and the tooling.  The
series of e789bd2, 853506d6c on 3541cb1b8, drops from 730fc8ada the
commits that removed `\dtDownExtra` of Archangelsky and `\dtDown` and
`\dtDownExtra` of 12-nicene-creed, which changed no contact count, so
93 commits; of the 49 pieces only Archangelsky and Ippolitov-Ivanov
differ from 53700f5c9.  It was pushed to MutopiaProject as 853506d6c.
The pair variants of the review of the old head, runs 50866483725 and
50918946139, are recorded on `mutopia/2026-12-21-review-1186a`.
