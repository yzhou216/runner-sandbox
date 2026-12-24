#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Writes a copy of the job graph of pages.yml of MutopiaProject at
# 4c9734611, with Nix, the caches, and GitHub Pages replaced by echo, and
# one failure injected:
#
#   gen/stub.sh NAME TIMEOUT PACK_FAIL CHECK_FAIL
set -euo pipefail
name=$1 timeout=$2 pack=$3 check=$4
cat <<YAML
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Job graph of pages.yml of MutopiaProject at 4c9734611, written by
# gen/stub.sh, with Nix, the caches, and GitHub Pages replaced by echo
name: mutopia review 1221b $name
on:
  push:
    paths:
      - .github/workflows/mutopia-review-1221b-$name.yml
permissions:
  contents: read
concurrency:
  group: \${{ github.workflow }}-\${{ github.ref }}
  cancel-in-progress: \${{ github.event_name == 'pull_request' }}
defaults:
  run:
    shell: bash
jobs:
  pieces:
    strategy:
      fail-fast: false
      matrix:
        shard: [1, 2, 3, 4]
    runs-on: ubuntu-latest
    timeout-minutes: $timeout
    env:
      SHARD: \${{ matrix.shard }}/\${{ strategy.job-total }}
      CACHE_KEY: pieces-\${{ matrix.shard }}-of-\${{ strategy.job-total }}-\${{ github.sha }}
    steps:
      - run: echo "restore \$CACHE_KEY"
      - run: echo prune
      - name: pack
        run: |
          echo "pack \$SHARD"
          $pack
      - if: github.ref == 'refs/heads/master'
        run: echo "save \$CACHE_KEY"
      - run: echo upload-artifact
  site:
    needs: pieces
    runs-on: ubuntu-latest
    timeout-minutes: 60
    permissions:
      contents: read
    steps:
      - run: echo unpack site summary
      - name: Check that every piece engraved
        run: |
          echo check
          $check
      - if: github.ref == 'refs/heads/master'
        run: echo upload-pages-artifact
  deploy:
    needs: site
    if: github.ref == 'refs/heads/master'
    runs-on: ubuntu-latest
    steps:
      - run: echo deploy
  result:
    needs: [pieces, site]
    if: always()
    runs-on: ubuntu-latest
    steps:
      - run: test "\$PIECES" = success && test "\$SITE" = success
        env:
          PIECES: \${{ needs.pieces.result }}
          SITE: \${{ needs.site.result }}
YAML
