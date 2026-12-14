#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: summarize.sh TRIAGE LIST OUT
#
# Counts the pieces of LIST that engraved in the build/ of the current
# directory, and writes to OUT/summary.txt that count, the status of each
# piece, the pieces that lack characters, and the first error and group of
# each piece that still fails.

set -o errexit -o nounset -o pipefail

triage=$1 list=$2 out=$3
mkdir -p -- "$out"
total=0 ok=0
: >"$out/status.txt"
while IFS= read -r piece; do
  total=$((total + 1))
  status=$(jq --raw-output .status "build/meta/$piece.json" 2>/dev/null || printf 'missing')
  [[ $status == ok ]] && ok=$((ok + 1))
  printf '%s %s\n' "$status" "$piece" >>"$out/status.txt"
done <"$list"
grep --invert-match '^ok ' "$out/status.txt" | cut -d' ' -f2 >"$out/still-failing.txt" || true
python3 -I "$triage/first-error.py" "$out/still-failing.txt" build/logs >"$out/first-errors.tsv"
python3 -I "$triage/group.py" "$out/first-errors.tsv" >"$out/groups.tsv"
{
  printf '%s of %s engraved\n' "$ok" "$total"
  if [[ -s build/glyphs.txt ]]; then
    printf '%s lack characters:\n' "$(wc -l <build/glyphs.txt)"
    sed 's/^/  /' build/glyphs.txt
  else
    printf 'none lacks characters\n'
  fi
  printf 'still failing, by group:\n'
  cut -f2 "$out/groups.tsv" | sort | uniq --count | sort --reverse --numeric-sort
  printf 'still failing, first errors:\n'
  cut -f1,2 "$out/first-errors.tsv"
} | tee "$out/summary.txt"
