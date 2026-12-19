#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: durations.sh RECORDS PIECES OUT
#
# Runs LilyPond again on the copy in build/ly of each score that the build
# engraved for A4, as each file of RECORDS records it (the working
# directory, then the arguments, separated by NUL), with
# tools/review-durations.ily as include-settings and without printing
# pages, and writes the REVIEW-END lines to OUT/durations.txt and the
# REVIEW-VAR lines to OUT/vars.txt, each after the piece and the file.
set -o errexit -o nounset -o pipefail

here=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
records=$1 pieces=$2 out=$3
[[ -n $records && -n $pieces && -n $out ]] || exit 2
mkdir -p -- "$out"
: >"$out/durations.txt"
: >"$out/vars.txt"
for rec in "$records"/*; do
  [[ -f $rec ]] || continue
  mapfile -d '' -t a <"$rec"
  cwd=${a[0]}
  args=("${a[@]:1}")
  [[ " ${args[*]} " == *paper-size=a4* ]] || continue
  file=${args[-1]}
  extra=()
  for x in "${args[@]}"; do
    [[ $x == -d* ]] && extra+=("$x")
  done
  rest=${cwd#*/ly/}
  name=${rest%%/*}
  sub=${rest#"$name"}
  piece=$(awk -v n="$name" -F/ '$NF == n' "$pieces" | head -n 1)
  if [[ -z $piece || ! -d build/ly/$piece$sub ]]; then
    printf '%s\t%s\tno copy (%s)\n' "${piece:-?}" "$file" "$cwd" | tee -a "$out/durations.txt"
    continue
  fi
  tmp=$(mktemp --directory)
  log=$tmp/log
  (cd -- "build/ly/$piece$sub" &&
    lilypond -dinclude-settings="$here/tools/review-durations.ily" -dno-print-pages \
      "${extra[@]}" --output="$tmp/out" "$file" </dev/null) >"$log" 2>&1 || echo "lilypond failed" >>"$log"
  grep -E 'REVIEW-END|lilypond failed|error' "$log" | sed "s|^|$piece\t$file ${extra[*]}\t|" | tee -a "$out/durations.txt" || true
  grep 'REVIEW-VAR' "$log" | sed "s|^|$piece\t$file\t|" >>"$out/vars.txt" || true
  grep -q 'REVIEW-END' "$log" || printf '%s\t%s\tno REVIEW-END\n' "$piece" "$file" | tee -a "$out/durations.txt"
  rm -rf -- "$tmp"
done
