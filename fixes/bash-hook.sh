#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Tests the fix for the bash hook that adds itself to an array
# PROMPT_COMMAND again on every evaluation, with the bash given:
#
#   fixes/bash-hook.sh SOURCE_DIR BASH OUT_DIR
#
# SOURCE_DIR is a checkout of the fix with its parent commit, the unfixed
# master.  The new TestBashHookInstallsOnce must fail with the hook of master
# and pass with the fixed one, and direnv's Go tests and bash suite must
# pass.  It exits 1 if any of that does not hold.
set -uo pipefail
src=$(cd "$1" && pwd) bash_bin=$2 out=$(mkdir -p "$3" && cd "$3" && pwd)

# Put the bash under test first on PATH, for the Go tests and the suite
bin=$(mktemp -d)
ln -s "$bash_bin" "$bin/bash"
export PATH=$bin:$PATH
bash --version | head -n 1 | tee "$out/version.txt"
go version | tee -a "$out/version.txt"
cd "$src" || exit 1
git log --format='%h %s' -2 | tee -a "$out/version.txt"

status=0
fail() { echo "FAIL: $*"; status=1; }

fixed=$(mktemp)
cp internal/cmd/shell_bash.go "$fixed"
git show HEAD~1:internal/cmd/shell_bash.go > internal/cmd/shell_bash.go
if go test -count=1 -run TestBashHookInstallsOnce -v ./internal/cmd/ > "$out/master-hook.log" 2>&1; then
  fail "TestBashHookInstallsOnce passes with the hook of master"
else
  echo "ok: TestBashHookInstallsOnce fails with the hook of master"
  grep -E -- '--- FAIL|want' "$out/master-hook.log"
fi
cp "$fixed" internal/cmd/shell_bash.go
git diff --exit-code --stat || fail "the fixed hook was not restored"

if go test -count=1 -v ./... > "$out/go-test.log" 2>&1; then
  echo "ok: go test ./..."
else
  fail "go test ./..."
  grep -E -- '--- FAIL|^FAIL' "$out/go-test.log"
fi
grep -E -- '--- (PASS|FAIL|SKIP): TestBashHook' "$out/go-test.log"

go build -o direnv . || fail "go build"
if bash ./test/direnv-test.bash > "$out/direnv-test-bash.log" 2>&1; then
  echo "ok: test/direnv-test.bash"
else
  fail "test/direnv-test.bash"
  tail -n 20 "$out/direnv-test-bash.log"
fi
exit "$status"
