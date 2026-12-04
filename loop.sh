#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# loop.sh N FILTER NAME: runs the tests that FILTER names N times, keeps the
# output of each run that fails in NAME.log, and fails if any run did, except
# for the old tree, whose failures only show
n=$1 filter=$2 name=$3 fails=0
: > "$name.log"
for i in $(seq "$n"); do
  cargo test --locked "$filter" > "run.out" 2>&1 || {
    fails=$((fails + 1))
    { echo "== run $i"; grep -E "^test .*FAILED|panicked|did not happen|follows" run.out; } >> "$name.log"
  }
done
echo "$name: $fails failures of $n runs"
cat "$name.log"
[ "$fails" -eq 0 ] || [ "$(basename "$PWD")" = cinq-old ]
