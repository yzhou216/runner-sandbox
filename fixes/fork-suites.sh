#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Tests the rewritten process-fork test of direnv:
#
#   fixes/fork-suites.sh SOURCE_DIR OUT_DIR [mutant]
#
# Without "mutant", the bash and zsh suites must pass, and no `sleep 60` that
# the test forked may be left running afterwards.  With "mutant", direnv is
# first changed to read the output of the .envrc until EOF, the bug that the
# test was written for, and the bash suite must then fail in process-fork.
# It exits 1 if any of that does not hold.
set -uo pipefail
src=$(cd "$1" && pwd) out=$(mkdir -p "$2" && cd "$2" && pwd) mode=${3:-}
cd "$src" || exit 1
status=0
fail() { echo "FAIL: $*"; status=1; }
leftovers() { pgrep -fl 'sleep 60' || true; }

if [ "$mode" = mutant ]; then
  sed -i.orig 's/if readErr != nil || bytes.Equal(line, \[\]byte("}\\n")) {/if readErr != nil {/' internal/cmd/rc.go
  git diff --stat internal/cmd/rc.go | tee "$out/mutant.txt"
  git diff --quiet internal/cmd/rc.go && { fail "the mutation did not apply"; exit 1; }
  go build -o direnv . || exit 1
  start=$(date +%s)
  if bash ./test/direnv-test.bash > "$out/mutant-bash.log" 2>&1; then
    fail "the bash suite passes with a direnv that waits for forked processes"
  else
    echo "ok: the bash suite fails after $(($(date +%s) - start)) s:"
    grep -E '^## Testing|FAILED' "$out/mutant-bash.log" | tail -n 2
    grep -q 'FAILED: direnv export waited' "$out/mutant-bash.log" ||
      fail "the failure is not the one of process-fork"
  fi
  exit "$status"
fi

go build -o direnv . || exit 1
leftovers > "$out/sleep-before.txt"
for shell in bash zsh; do
  start=$(date +%s)
  if "$shell" "./test/direnv-test.$shell" > "$out/$shell.log" 2>&1; then
    echo "ok: test/direnv-test.$shell in $(($(date +%s) - start)) s"
  else
    fail "test/direnv-test.$shell"
    tail -n 20 "$out/$shell.log"
  fi
  grep -A3 '^## Testing process-fork' "$out/$shell.log"
done
sleep 1
leftovers | tee "$out/sleep-after.txt"
if ! diff "$out/sleep-before.txt" "$out/sleep-after.txt" > /dev/null; then
  fail "a forked sleep 60 is still running"
fi
exit "$status"
