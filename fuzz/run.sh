#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Run the fuzz test of a built server test binary in FUZZ_SHARDS processes,
# each playing every FUZZ_SHARDS-th seed, and collect the reports.  A second
# phase plays FUZZ_LONG_SEEDS seeds of FUZZ_LONG_TICKS ticks each, which is
# past the point where lightyear's 16-bit tick counter wraps around.  Set
# FUZZ_LONG_SEEDS=0 to skip it.  The FUZZ_* variables that fuzz.rs reads pass
# through.

set -uo pipefail

bin=${1:?usage: fuzz/run.sh <server test binary> [output directory]}
out=${2:-out}
shards=${FUZZ_SHARDS:-$(nproc)}
budget=${FUZZ_BUDGET_SECS:-480}
shrink=${FUZZ_SHRINK_SECS:-120}
long_seeds=${FUZZ_LONG_SEEDS:-$shards}
long_ticks=${FUZZ_LONG_TICKS:-70000}
long_base=${FUZZ_LONG_SEED_BASE:-100001}
long_shrink=${FUZZ_LONG_SHRINK_SECS:-60}

here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"
status=0
shopt -s nullglob

# Replay the saved reproducers first; a replay fails while its problem is there
for trace in "$here"/repro/*.trace; do
  name=$(basename "$trace" .trace)
  code=0
  FUZZ_REPLAY=$trace timeout 300 \
    "$bin" tests::fuzz::fuzz --exact --ignored --nocapture --test-threads 1 \
    > "$out/replay-$name.log" 2>&1 || code=$?
  result=$([ "$code" -eq 0 ] && echo passes || echo "fails (exit $code)")
  echo "replay $name: $result" | tee -a "$out/replays.txt"
  grep -h -E '^(REPLAY|COUNTS|VIOLATION|PANIC)' -A1 "$out/replay-$name.log" | head -n 8
done

# Run one phase: name, then the variables for fuzz.rs
phase() {
  local name=$1 shard code
  shift
  local pids=()
  for shard in $(seq 0 $((shards - 1))); do
    # Seeds started before the budget runs out still finish, so leave room
    env "$@" FUZZ_SHARD="$shard" FUZZ_SHARDS="$shards" \
      timeout --kill-after=30 $((budget + shrink + 900)) \
      "$bin" tests::fuzz::fuzz --exact --ignored --nocapture --test-threads 1 \
      > "$out/$name-$shard.log" 2>&1 &
    pids+=("$!")
  done
  for shard in "${!pids[@]}"; do
    code=0
    wait "${pids[$shard]}" || code=$?
    echo "$name shard $shard exit $code" | tee -a "$out/exits.txt"
    [ "$code" -eq 0 ] || status=1
  done
}

phase shard FUZZ_BUDGET_SECS="$budget" FUZZ_SHRINK_SECS="$shrink"
if [ "$long_seeds" -gt 0 ]; then
  phase long FUZZ_SEEDS="$long_seeds" FUZZ_SEED_BASE="$long_base" FUZZ_TICKS="$long_ticks" \
    FUZZ_BUDGET_SECS="$budget" FUZZ_SHRINK_SECS="$long_shrink"
fi

logs=("$out"/shard-*.log "$out"/long-*.log)
grep -h -E '^(SUMMARY|ORDERS)' "${logs[@]}" > "$out/summary.txt"
grep -h -E '^(COUNTS|VIOLATION|PANIC|SHRINK)' "${logs[@]}" > "$out/failures.txt"
awk '/^--- trace ---$/ { keep = 1 } keep { print } /^--- end trace ---$/ { keep = 0 }' \
  "${logs[@]}" > "$out/traces.txt"
# One line per seed without the timing, to compare snapshots seed by seed
grep -h -E '^seed [0-9]+:' "${logs[@]}" | sed -E 's/ ticks in [0-9.]+ s,/ ticks,/' \
  | sort -n -k 2 > "$out/seeds.txt"
cat "$out/summary.txt"
echo "failure lines: $(wc -l < "$out/failures.txt")"
head -n 60 "$out/failures.txt"
exit "$status"
