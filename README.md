<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: every piece engraved with the retry for compressed pages (MutopiaProject#1206) and with LilyPond MR 3310

`.github/workflows/mutopia-compressed-pages.yml` engraves every piece of
MutopiaProject at `piece-tools` (MutopiaProject#1149) on `ubuntu-latest`,
in the 16 shards of its Pages workflow, in these trees:

- `old`: LilyPond 2.26.0, the tree as it is.
- `new`: with `mutopia-compressed-pages/0001-compressed-pages.patch`, the
  commit of `compressed-pages` (MutopiaProject#1206).  When LilyPond
  compresses pages of a score, `engrave_spaced` engraves it again for that
  paper size with `page-breaking-system-system-spacing.padding` set
  through `-dinclude-settings`, and keeps the run with the fewest
  compressed pages.
- `dev`: LilyPond 2.27.6 from its release tarball, with
  `0002-lilypond-2.27.6.patch`.  The merge request needs `Pure_context`,
  which LilyPond has had since 2.27.6, so it does not build on 2.26.0.
- `mr`: `dev` with `0003-lilypond-tuplet-mr.patch`, which has the flake
  fetch the two commits of LilyPond merge request 3310
  <https://gitlab.com/lilypond/lilypond/-/merge_requests/3310>, 9b9cd1570
  and 11b2b78ee7, from `yiyuz/lilypond`.  They estimate the height of note
  columns and tuplets for page breaking.
- `mr-new`: `mr` with the retry of `new`.

The `lilypond` job builds LilyPond 2.27.6 with and without the merge
request, in about 5 minutes, and passes it to the shards as a binary
cache.  `mutopia-compressed-pages/collect.sh` keeps the checksums of every
published file, the pages of every PDF, the logs and metadata, and the
PDFs of the pieces with compressed pages and of those in
`mutopia-compressed-pages/pieces.txt`.  `mutopia-compressed-pages/compare.sh`
compares two trees; with `--retry` it fails if a piece engraves in one
only, or if the files of a piece that the second tree did not engrave
again differ.

## Runs

- [50143631978](https://github.com/yzhou216/runner-sandbox/actions/runs/50143631978),
  `old` and `new` at `piece-tools` 1f92aa077, paddings 4, 6, and 8:
  compressed pages 158 in 77 pieces before, 65 in 33 after; the files of
  46 pieces change, all engraved again, and their PDFs go from 1390 to
  1470 pages.  `GriegE/O46/Dans_l_antre_du_roi_de_la_montagne` goes from
  4 A4 pages (2 compressed) to 6, with 3 systems on pages 3 and 4, and its
  letter edition needs only padding 1.5.
- [50147572796](https://github.com/yzhou216/runner-sandbox/actions/runs/50147572796),
  `old` and `new` at 1f92aa077, paddings 2, 3, 4, 6, and 8: the same 1814
  pieces engrave in both, 314 fail in both, compressed pages 158 in 77
  pieces before and 65 in 33 after, the files of the same 46 pieces
  change, and their PDFs go from 1390 to 1450 pages, 17 of them with the
  same page count.  The slowest shard took 19 minutes;
  `HandelGF/HWV17/giulio-cesare`, whose 2 compressed pages stay, took
  620 s instead of 218 s.
- [50165222138](https://github.com/yzhou216/runner-sandbox/actions/runs/50165222138),
  all five trees at 9fa853fff, cancelled: LilyPond 2.27.6 takes more than
  the memory of the runner on `ChopinFF/O52/ballade-4`, which stopped the
  runners of `mr 16` and `mr-new 16` ("The runner has received a shutdown
  signal") and kept `dev 16` running for more than 30 minutes.  Locally, it passed
  3 GB in 33 s and asked for 18 GB more; 2.26.0 engraves it in 18 s.
  The engrave step now caps the virtual memory of each process at 6 GiB,
  which fails that piece alone.
- [50173989267](https://github.com/yzhou216/runner-sandbox/actions/runs/50173989267),
  all five trees at 9fa853fff, all 83 jobs passed.  The compare job of
  this run unpacked `results-mr-*`, which also matches `results-mr-new-*`,
  so its `mr` was `mr-new`; the workflow now unpacks the shards by
  number.  `mutopia-compressed-pages/run-50173989267/` holds the
  comparisons made again from the artifacts of the run with the fixed
  unpacking.  `old` and `new` give the same counts as 50147572796.

  | Tree     | Pieces ok | Compressed pages | Pieces with them | A4 pages | Letter pages |
  |----------|-----------|------------------|------------------|----------|--------------|
  | `old`    | 1814      | 158              | 77               | 9704     | 10017        |
  | `new`    | 1814      | 65               | 33               | 9732     | 10049        |
  | `dev`    | 1804      | 168              | 78               | 9620     | 9943         |
  | `mr`     | 1804      | 131              | 57               | 9663     | 10002        |
  | `mr-new` | 1804      | 77               | 32               | 9683     | 10021        |

  - From `dev` to `mr`, the compressed pages of 22 pieces (33 pages) go,
    4 more pieces have fewer, and `LisztF/ballade` gets 1.  The page
    count of 82 pieces changes; 66 of them had no compressed page in
    `dev`, and they gain 32 A4 and 46 letter pages.  The first violin of
    `CecereC/gimo-60` in letter goes from 2 full pages to 3, the third
    with one system.
  - From `new` to `mr-new`, the compressed pages differ in 3 pieces:
    `ChopinFF/O10/chopin-op-10-09-wfi` and `KoppraschG/O6/KoppraschEtudesOp6`
    go from 1 to 0, and `DvorakA/O70/DvorakSYMPH7` goes from 0 to 14, as
    in `dev`, a change of 2.27.6; with the retry it took 1077 s instead
    of 55 s.
  - `dev` fails on 10 more pieces than `old`.
