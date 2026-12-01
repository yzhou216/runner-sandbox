#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: loop.sh TREE PROFILE
# Builds the tests of TREE once, then loops the hang test alone, loops the
# lifecycle and late tests, runs the whole suite a few times, and repeats
# the loop of the hang test with every core busy.  Prints the failures.
set -uo pipefail
tree=$1 profile=$2
flag=""; [ "$profile" = release ] && flag=--release
cd "$tree"
export CARGO_TARGET_DIR=$GITHUB_WORKSPACE/target FONTCONFIG_FILE=/dev/null
name=the_show_closing_while_the_file_opens_starts_no_sound_and_the_next_show_plays_its_own
cargo test $flag --no-run 2>&1 | tail -3
bin=$(cargo test $flag --no-run --message-format=json 2>/dev/null |
  sed -n 's/.*"executable":"\([^"]*\)".*/\1/p' | tail -1)
echo "test binary: $bin"
fails() { local n=0 total=$1; shift; local i; for ((i = 0; i < total; i++)); do
  "$@" > out.log 2>&1 || { n=$((n + 1)); echo "--- failure $n at run $i"; tail -n 15 out.log; }; done; echo "RESULT $tree $profile $label: $n of $total runs failed"; }
label="hang test alone, serial"
fails 200 "$bin" "$name" --test-threads=1
label="lifecycle and late, serial"
fails 40 "$bin" --test-threads=1 audio::tests::lifecycle audio::tests::late
label="lifecycle and late, parallel"
fails 100 "$bin" audio::tests::lifecycle audio::tests::late
label="whole suite, parallel"
fails 5 "$bin"
if [ "$(uname)" = Linux ]; then
  for _ in $(seq $(($(nproc) * 2))); do (timeout 900 sh -c 'while :; do :; done' &) ; done
  label="hang test alone, serial, cores busy"
  fails 200 "$bin" "$name" --test-threads=1
  label="lifecycle and late, parallel, cores busy"
  fails 40 "$bin" audio::tests::lifecycle audio::tests::late
  pkill -f 'while :; do :; done' || true
fi
