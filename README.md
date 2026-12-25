<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1218 (catalog-keys f73fd8005) review r: full builds, make check, stamps

Runners: ubuntu-latest, LilyPond 2.26.0 of the MutopiaProject flake.

- Run 51742476577 (`mutopia-review-1218r.yml`): full `make pack` of
  every piece in 16 shards for master 6cf8b654c (m), catalog-keys
  f73fd8005 (c), and strict-ci 4c9734611 with f73fd8005 merged (s, patch
  `mutopia-1218r/merge.patch`), then `make --keep-going check` per
  variant.
  - s: `make check` exit 0, no failed piece.
  - m and c: the same 313 failed pieces of 2135; no log has "no such
    key" in either.
  - scenario (`mutopia-1218r/scenario.sh`, m and c): scratch pieces with
    unknown keys, then the catalog gains an unrelated key, then the keys.
    At c the pieces fail on the new check; NewKeyP and #"NewKeyX" are
    engraved again when the catalog gains them; the forms of keys()'s
    examples (NewKeyY, NewKeyA, NewKeyB) are not; no change and an
    unrelated key engrave nothing.  At m, #"NewKeyX" is not engraved again.
  - compare job failed on a SIGPIPE in the script; rerun below.
- Run 51745509947 (`mutopia-review-1218r-compare.yml`): m against c from
  the artifacts of 51742476577.  dist/ftp differs only in
  there-is-sweet-music-lys.zip; stamps differ only in the engrave-piece.sh
  line and the three pieces; meta only in the source size of Elgar; logs
  only in temporary paths, script line numbers, and Fontconfig noise.
  master-check: master with build-aux of f73fd8005 fails the three pieces
  on the four distinct values (five lines) that the PR changes.
