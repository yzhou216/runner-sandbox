#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Add the benchmark to a snapshot of the course repository: copy bench.rs to
# server/src/tests/ and declare it in server/src/tests.rs.  Add the per-system
# profile in profile.rs only when the snapshot still defines the systems that
# it names.
#
# Usage: apply.sh <snapshot directory>

set -euo pipefail

bench=$(dirname "$(realpath "$0")")
snapshot=${1:?usage: apply.sh <snapshot directory>}
src=$snapshot/server/src

cp "$bench/bench.rs" "$src/tests/bench.rs"
printf '\nmod bench;\n' >>"$src/tests.rs"

missing=()
for system in gravity deactivate_if_stuck delete_full_lines spawn_next_tetromino; do
	grep -Eq "^pub fn $system\b" "$src/game_logic.rs" || missing+=("$system")
done

if ((${#missing[@]} == 0)); then
	cp "$bench/profile.rs" "$src/tests/profile.rs"
	printf 'mod profile;\n' >>"$src/tests.rs"
	echo "Added the benchmark and the per-system profile to $snapshot"
else
	echo "Added the benchmark to $snapshot; skipped the profile, which needs ${missing[*]} in game_logic.rs"
fi
