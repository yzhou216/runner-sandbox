#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Apply a sandbox-only patch to the milestone-2 snapshot, run the server tests
# that FILTER (a nextest filterset, all() by default) selects, and check which
# of them fail.  With no expected failures, every selected test must pass;
# otherwise each expected test in tests::multi_client must fail, and no other
# test may fail.
#
# Usage: experiment.sh <patch> <log> [expected failing test]...
set -euo pipefail

patch=$1
log=$2
shift 2
filter=${FILTER:-all()}
root=$(git rev-parse --show-toplevel)

git -C "$root" checkout -q -- milestone-2
git -C "$root" apply "$patch"
git -C "$root" diff
status=0
(cd "$root/milestone-2/server" &&
  cargo nextest run --features test --no-fail-fast --color never -E "$filter") \
  >"$log" 2>&1 || status=$?
git -C "$root" checkout -q -- milestone-2

grep -E '^ *(PASS|FAIL|TIMEOUT|SIG[A-Z]+|ABORT|Summary) ' "$log" || true
failed=$(grep -E '^ *(FAIL|TIMEOUT|SIG[A-Z]+|ABORT) \[' "$log" |
  grep -oE 'tests::[A-Za-z0-9_:]+' | sort -u || true)
echo "Exit status: $status"
echo "Failed tests:"
echo "${failed:-(none)}"

fail() {
  tail -n 80 "$log"
  echo "::error::$1"
  exit 1
}
if [ $# -eq 0 ]; then
  [ "$status" -eq 0 ] && [ -z "$failed" ] || fail "expected every test to pass"
  exit 0
fi
[ -n "$failed" ] || fail "expected failures, but no test failed"
unexpected=$(grep -v '^tests::multi_client::' <<<"$failed" || true)
[ -z "$unexpected" ] || fail "tests outside multi_client failed: $unexpected"
for test in "$@"; do
  grep -qx "tests::multi_client::$test" <<<"$failed" || fail "$test did not fail"
done
