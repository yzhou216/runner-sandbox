#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Run the fuzz test of a built server test binary in FUZZ_SHARDS processes,
# each playing every FUZZ_SHARDS-th seed, and collect the reports.  The FUZZ_*
# variables that fuzz.rs reads pass through.

set -uo pipefail

bin=${1:?usage: fuzz/run.sh <server test binary> [output directory]}
out=${2:-out}
shards=${FUZZ_SHARDS:-$(nproc)}
budget=${FUZZ_BUDGET_SECS:-480}
shrink=${FUZZ_SHRINK_SECS:-120}
# Seeds started before the budget runs out still finish, so leave some room
limit=$((budget + shrink + 600))

mkdir -p "$out"
pids=()
for shard in $(seq 0 $((shards - 1))); do
  FUZZ_SHARD=$shard FUZZ_SHARDS=$shards FUZZ_BUDGET_SECS=$budget FUZZ_SHRINK_SECS=$shrink \
    timeout --kill-after=30 "$limit" \
    "$bin" tests::fuzz::fuzz --exact --ignored --nocapture --test-threads 1 \
    > "$out/shard-$shard.log" 2>&1 &
  pids+=("$!")
done

status=0
for shard in "${!pids[@]}"; do
  code=0
  wait "${pids[$shard]}" || code=$?
  echo "shard $shard exit $code" | tee -a "$out/exits.txt"
  [ "$code" -eq 0 ] || status=1
done

grep -h -E '^(SUMMARY|ORDERS)' "$out"/shard-*.log > "$out/summary.txt"
grep -h -E '^(COUNTS|VIOLATION|PANIC|SHRINK)' "$out"/shard-*.log > "$out/failures.txt"
awk '/^--- trace ---$/ { keep = 1 } keep { print } /^--- end trace ---$/ { keep = 0 }' \
  "$out"/shard-*.log > "$out/traces.txt"
cat "$out/summary.txt"
echo "failure lines: $(wc -l < "$out/failures.txt")"
head -n 60 "$out/failures.txt"
exit "$status"
