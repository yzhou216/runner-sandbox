#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs the test binaries of the trees in BINS (a directory of files named after
# the trees) five rounds over, alternating the trees in each round, so that
# every tree runs on the same machine under the same load
#
# Usage: run.sh BINS SHOW OUT
set -uo pipefail
bins=$1 show=$2 out=$3
mkdir -p "$out"
for round in 1 2 3 4 5 6 7 8; do
  for bin in "$bins"/*; do
    tree=$(basename "$bin")
    {
      echo "== $tree round $round"
      "$bin" timing --ignored --nocapture --test-threads=1 2>&1 | grep -E 'cues:'
      "$bin" speed --ignored --nocapture --test-threads=1 2>&1 | grep -E 'cues:'
      SHOW=$show "$bin" opening_and_saving --ignored --nocapture --test-threads=1 2>&1 | grep -E '_ms'
    } >> "$out/same.log"
  done
done
