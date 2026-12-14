#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: run.sh EXP OUT, in the shell of the flake of MutopiaProject
#
# Runs LilyPond on each minimal input EXP/*.ly and writes the exit status
# of each run to OUT/status.txt, with the messages and the PDFs next to it.
set -o nounset -o pipefail

exp=$(realpath -- "$1")
mkdir -p -- "$2"
out=$(realpath -- "$2")
: >"$out/status.txt"
lilypond --version | head -n 1 | tee "$out/version.txt"

run() {
  local name=$1 dir=$2 file=$3 status=0
  (cd -- "$dir" && lilypond -dno-point-and-click -dpaper-size=a4 --output="$out/$name" "$file") \
    >"$out/$name.log" 2>&1 </dev/null || status=$?
  printf '%s %s\n' "$status" "$name" | tee -a "$out/status.txt"
}

for f in "$exp"/*.ly; do
  n=${f##*/}
  run "${n%.ly}" "$exp" "$n"
done
