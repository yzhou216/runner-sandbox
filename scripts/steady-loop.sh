#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Loops tests of a cargo test binary, idle and with every core busy, and
# runs the whole binary in parallel a few times:
#   steady-loop.sh BINARY LABEL
set -uo pipefail
bin=$1 label=$2
target=a_run_whose_only_device_reopens_keeps_the_sound
joining=a_sound_that_starts_on_a_device_plays_on_from_where_the_run_is
routing=back::audio::tests::routing::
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
  local mode=$1 name=$2 filter=$3 failed=0
  for i in $(seq "$runs"); do
    "$bin" "$filter" --test-threads=1 > "out/$label-$mode-$name-$i.txt" 2>&1 || {
      failed=$((failed + 1))
      cp "out/$label-$mode-$name-$i.txt" "out/$label-$mode-$name-fail-$i.txt"
    }
    rm -f "out/$label-$mode-$name-$i.txt"
  done
  echo "$label $mode $name: $failed of $runs failed" | tee -a "$log"
}

# Counts the runs in which an audio test failed, apart from the others that
# the load makes fail, such as a test of time
suite() {
  local mode=$1 failed=0 rounds=${SUITES:-3}
  for r in $(seq "$rounds"); do
    for p in 1 2 3 4 5; do
      "$bin" > "out/$label-$mode-suite-$r-$p.txt" 2>&1 &
    done
    wait
    for p in 1 2 3 4 5; do
      f=out/$label-$mode-suite-$r-$p.txt
      if command grep -q 'back::audio::.* \.\.\. FAILED' "$f"; then
        failed=$((failed + 1))
        command grep 'back::audio::.* \.\.\. FAILED' "$f" | tee -a "$log"
      else
        rm "$f"
      fi
    done
  done
  echo "$label $mode full suite: audio tests failed in $failed of $((rounds * 5)) runs" | tee -a "$log"
}

loop idle target "$target"
loop idle joining "$joining"
loop idle routing "$routing"
suite idle
busy
loop busy target "$target"
loop busy joining "$joining"
calm
