#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs the config, database, and mode::operation unit tests of cc-switch-cli at
# upstream commit BASE, with the fix commits FIXES cherry-picked when $1 is
# "fixed", in the sandboxed environment of upstream's CI.  Writes
# out/cargo-<os>-$1.log.
set -euo pipefail

variant=$1
out=$PWD/out
mkdir -p "$out"
log=$out/cargo-$(uname -s)-$variant.log

git init -q src && cd src
git fetch -q --depth 20 https://github.com/SaladDay/cc-switch-cli "$BASE"
git checkout -q FETCH_HEAD
if [ "$variant" = fixed ]; then
  for commit in $FIXES; do
    git fetch -q --depth 2 https://github.com/yzhou216/cc-switch-cli "$commit"
    git -c user.name=ci -c user.email=ci@localhost cherry-pick "$commit"
  done
fi
git log --oneline -3

cd src-tauri
sandbox_home=$(mktemp -d)
export HOME=$sandbox_home USERPROFILE=$sandbox_home
export CC_SWITCH_CONFIG_DIR=$sandbox_home/.cc-switch
export CLAUDE_CONFIG_DIR=$sandbox_home/.claude CODEX_HOME=$sandbox_home/.codex
export XDG_CONFIG_HOME=$sandbox_home/.config XDG_RUNTIME_DIR=$sandbox_home/.runtime
export XDG_STATE_HOME=$sandbox_home/.state RUST_TEST_THREADS=1

status=0
cargo test --lib -- config::tests:: database::tests:: mode::operation::tests:: \
  >"$log" 2>&1 || status=$?
grep -E "init_rejects_unsafe_config_dir|validate_config_dir_rejects_tmp|a_publish_that_fails" "$log" || true
grep -E "^failures:$" -A40 "$log" | grep -E "^    [a-z_:]+$" || true
grep -E "test result:" "$log" || true
exit "$status"
