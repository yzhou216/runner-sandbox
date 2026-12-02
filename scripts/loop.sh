#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# loop.sh BINARY COUNT LABEL: runs the network tests of a test binary COUNT
# times, idle and then with every core busy, and counts the failed runs
set -uo pipefail
bin=$1 count=$2 label=$3
cores=$(nproc 2> /dev/null || sysctl -n hw.ncpu)
echo "$cores cores"
loops() {
  mode=$1
  log=$PWD/../loop-$label-$mode.txt
  : > "$log"
  failed=0
  start=$(date +%s)
  for i in $(seq "$count"); do
    out=$("$bin" back::network:: 2>&1) || {
      failed=$((failed + 1))
      printf '=== run %s\n%s\n' "$i" "$out" >> "$log"
    }
  done
  echo "RESULT $label $mode: $failed of $count runs failed, $(($(date +%s) - start)) s"
}
loops idle
for _ in $(seq "$cores"); do (while :; do :; done) & done
loops busy
kill $(jobs -p) 2> /dev/null
exit 0
