<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: every piece engraved with and without the retry for compressed pages (MutopiaProject#1206)

`.github/workflows/mutopia-compressed-pages.yml` engraves every piece of
MutopiaProject at `piece-tools` (1f92aa077, MutopiaProject#1149) with
LilyPond 2.26.0 on `ubuntu-latest`, in the 16 shards of its Pages workflow:

- `old`: the tree as it is.
- `new`: with `mutopia-compressed-pages/0001-compressed-pages.patch`, the
  commit of `compressed-pages` (MutopiaProject#1206).  When LilyPond
  compresses pages of a score, `engrave_spaced` engraves it again for that
  paper size with `page-breaking-system-system-spacing.padding` set
  through `-dinclude-settings`, and keeps the run with the fewest
  compressed pages.

`mutopia-compressed-pages/collect.sh` keeps the checksums of every
published file, the logs and metadata, and the PDFs of the pieces with
compressed pages.  `mutopia-compressed-pages/compare.sh` compares the two
builds and fails if a piece engraves in one only, or if the files of a
piece that `new` did not engrave again differ.

## Runs

- [50143631978](https://github.com/yzhou216/runner-sandbox/actions/runs/50143631978),
  paddings 4, 6, and 8: compressed pages 158 in 77 pieces before, 65 in 33
  after; the files of 46 pieces change, all engraved again, and their PDFs
  go from 1390 to 1470 pages.  `GriegE/O46/Dans_l_antre_du_roi_de_la_montagne`
  goes from 4 A4 pages (2 compressed) to 6, with 3 systems on pages 3
  and 4, and its letter edition needs only padding 1.5.
- [50147572796](https://github.com/yzhou216/runner-sandbox/actions/runs/50147572796),
  paddings 2, 3, 4, 6, and 8: the same 1814 pieces engrave in both, 314
  fail in both, compressed pages 158 in 77 pieces before and 65 in 33
  after, the files of the same 46 pieces change, and their PDFs go from
  1390 to 1450 pages, 17 of them with the same page count.  The slowest
  shard took 19 minutes; `HandelGF/HWV17/giulio-cesare`, whose 2
  compressed pages stay, took 620 s instead of 218 s.
