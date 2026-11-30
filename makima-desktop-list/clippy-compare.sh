#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Compares the clippy warnings of each variant with the change of this
# session against the same variant without it, by file and message, so
# that moved code compares equal.  It fails on a warning that only the
# variant with the change has.
#
# Usage: clippy-compare.sh <directory with cargo-<variant>/results>
set -euo pipefail

dir=$1
status=0
for pair in "base pr" "67 67-pr" "68 68-pr" "67-68 67-68-pr"; do
  read -r without with <<<"$pair"
  a=$dir/cargo-$without/results/clippy.warnings
  b=$dir/cargo-$with/results/clippy.warnings
  new=$(comm -13 "$a" "$b")
  gone=$(comm -23 "$a" "$b")
  echo "- $with against $without: $(wc -l <"$a") and $(wc -l <"$b") warnings; new: ${new:+$(wc -l <<<"$new")}${new:-0}; gone: ${gone:+$(wc -l <<<"$gone")}${gone:-0}"
  if [ -n "$new" ]; then
    sed 's/^/  - new: /' <<<"$new"
    status=1
  fi
  [ -z "$gone" ] || sed 's/^/  - gone: /' <<<"$gone"
done
exit "$status"
