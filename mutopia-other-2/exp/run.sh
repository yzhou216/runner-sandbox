#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: run.sh EXP OUT, in the shell of the flake of MutopiaProject
#
# Runs LilyPond on each minimal input EXP/*.ly, and on each entry of the
# crashing pieces and their variants in EXP/../exp-ftp, after converting a
# copy of each with convert-ly as build-aux/engrave-piece.sh does, and
# writes the exit status of each run to OUT/status.txt, with the messages
# and the PDFs next to it.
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

piece() {
  local name=$1 src=$2 dir lys file version
  shift 2
  dir=$(mktemp -d)/$name
  cp -r -- "$src" "$dir"
  lys=$(find "$dir" -maxdepth 1 -type d -name '*-lys' | head -n 1)
  lowest=$(find "$dir" -name '*.ly' -exec sed -nE 's/^\xef?\xbb?\xbf?[[:space:]]*\\version[[:space:]]*"([0-9.]+)".*/\1/p' {} + | sort -V | head -n 1)
  while IFS= read -r file; do
    version=$(sed -nE '/\\version/{s/.*\\version[[:space:]]*"([0-9.]+)".*/\1/p;q}' "$file")
    if [[ -n $version ]]; then
      convert-ly --loglevel=WARN --edit "$file" </dev/null >/dev/null 2>&1
    else
      convert-ly --loglevel=WARN --edit --from="$lowest" --no-version "$file" </dev/null >/dev/null 2>&1
    fi
  done < <(find "$dir" -type f \( -name '*.ly' -o -name '*.ily' \))
  for file in "$@"; do
    run "$name-${file%.ly}" "$lys" "$file"
  done
}

piece hwv370-a ftp/HandelGF/HWV370/hwv370 HWV370-score.ly HWV370-violin.ly
for v in b c d; do
  piece "hwv370-$v" "$exp/../exp-ftp/Exp/hwv370-$v" HWV370-score.ly HWV370-violin.ly
done
piece erl-a ftp/SchubertF/D328/Erlkoenig_alt Erlkoenig_alt.ly
for v in b c d; do
  piece "erl-$v" "$exp/../exp-ftp/Exp/erl-$v" Erlkoenig_alt.ly
done
