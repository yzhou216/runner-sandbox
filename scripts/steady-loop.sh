#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Loops one test of a cargo test binary, idle and with every core busy, and
# runs the whole binary in parallel a few times:
#   steady-loop.sh BINARY LABEL
set -uo pipefail
bin=$1 label=$2
filter=a_run_whose_only_device_reopens_keeps_the_sound
runs=${RUNS:-200}
cores=$(nproc 2> /dev/null || sysctl -n hw.ncpu)
mkdir -p out
log=out/$label.log

busy() {
  spinners=()
  for _ in $(seq $((cores * 2))); do
    (while :; do :; done) &
    spinners+=($!)
  done
}
calm() { kill "${spinners[@]}" 2> /dev/null; wait 2> /dev/null; spinners=(); }

loop() {
  local mode=$1 failed=0
  for i in $(seq "$runs"); do
    "$bin" "$filter" --test-threads=1 > "out/$label-$mode-$i.txt" 2>&1 || {
      failed=$((failed + 1))
      cp "out/$label-$mode-$i.txt" "out/$label-$mode-fail-$i.txt"
    }
    rm -f "out/$label-$mode-$i.txt"
  done
  echo "$label $mode single test: $failed of $runs failed" | tee -a "$log"
}

suite() {
  local mode=$1 failed=0 rounds=${SUITES:-3}
  for r in $(seq "$rounds"); do
    for p in 1 2 3 4 5; do
      "$bin" > "out/$label-$mode-suite-$r-$p.txt" 2>&1 &
    done
    wait
    for p in 1 2 3 4 5; do
      if command grep -q 'test result: ok' "out/$label-$mode-suite-$r-$p.txt"; then
        rm "out/$label-$mode-suite-$r-$p.txt"
      else
        failed=$((failed + 1))
      fi
    done
  done
  echo "$label $mode full suite: $failed of $((rounds * 5)) runs failed" | tee -a "$log"
}

"$bin" --list 2> /dev/null | command grep "$filter" | tee -a "$log"
loop idle
suite idle
busy
loop busy
suite busy
calm
