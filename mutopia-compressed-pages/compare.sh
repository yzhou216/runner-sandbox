#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: compare.sh OLD NEW
#
# Compares two builds of every piece, each the shards of collect.sh
# extracted into one directory: the status of each piece, the compressed
# pages and the padding of each score engraved again, the seconds that
# the pieces took, and the checksums of the published files.  Fails if a
# piece engraves in one build only, or if the files of a piece that NEW
# did not engrave again differ.

set -o errexit -o nounset -o pipefail
export LC_ALL=C

old=$1
new=$2
fail=0

# Field NAME of each piece's metadata in DIR, as lines of the piece and
# the value
field() {
  local dir=$1 name=$2
  find "$dir/build/meta" -name '*.scm' | while IFS= read -r meta; do
    piece=${meta#"$dir"/build/meta/}
    printf '%s\t%s\n' "${piece%.scm}" \
      "$(sed --quiet --regexp-extended "s/^ *\\($name \\. ([^)]*)\\).*/\\1/p" "$meta" | head -1)"
  done | sort
}

# Compressed pages of each piece in DIR, as lines of the piece and count
compressed() {
  local dir=$1
  find "$dir/build/logs" -name '*.log' | while IFS= read -r log; do
    piece=${log#"$dir"/build/logs/}
    printf '%s\t%s\n' "${piece%.log}" "$(grep --count 'has been compressed' "$log" || true)"
  done | sort
}

for tree in "$old" "$new"; do
  field "$tree" status >"$tree.status"
  field "$tree" seconds >"$tree.seconds"
  field "$tree" warnings >"$tree.warnings"
  compressed "$tree" >"$tree.compressed"
  cat "$tree"/results/sums-*.txt | sort -k 2,2 >"$tree.sums"
done

printf '== Pieces\n'
for tree in "$old" "$new"; do
  printf '%s: %d pieces, %d ok, %d failed, %d seconds, %d warnings, %d compressed pages in %d pieces\n' "$tree" \
    "$(wc -l <"$tree.status")" \
    "$(awk -F '\t' '$2 == "ok"' "$tree.status" | wc -l)" \
    "$(awk -F '\t' '$2 == "failed"' "$tree.status" | wc -l)" \
    "$(awk -F '\t' '{ s += $2 } END { print s + 0 }' "$tree.seconds")" \
    "$(awk -F '\t' '{ s += $2 } END { print s + 0 }' "$tree.warnings")" \
    "$(awk -F '\t' '{ s += $2 } END { print s + 0 }' "$tree.compressed")" \
    "$(awk -F '\t' '$2 > 0' "$tree.compressed" | wc -l)"
done

printf '\n== Status that differs\n'
if ! diff "$old.status" "$new.status"; then
  fail=1
fi

printf '\n== Pieces with compressed pages or scores engraved again: compressed pages old new, seconds old new, padding of each score\n'
join -t $'\t' "$old.compressed" "$new.compressed" |
  join -t $'\t' - "$old.seconds" | join -t $'\t' - "$new.seconds" |
  while IFS=$'\t' read -r piece c_old c_new s_old s_new; do
    again=$(sed --quiet 's/^\(.*\): engraved again with page-breaking-system-system-spacing\.padding = \([0-9]*\) .*/[\1: \2]/p' \
      "$new/build/logs/$piece.log" | tr '\n' ' ')
    if ((c_old > 0 || c_new > 0)) || [[ -n $again ]]; then
      printf '%-50s %3s %3s %6s %6s  %s\n' "$piece" "$c_old" "$c_new" "$s_old" "$s_new" "$again"
    fi
  done

# Pieces of each published file that differs
printf '\n== Pieces whose published files differ\n'
join -1 2 -2 2 -a 1 -a 2 -e none -o 0,1.1,2.1 "$old.sums" "$new.sums" |
  awk '$2 != $3 { sub(/^\.\//, "", $1); n = split($1, p, "/"); d = p[1]; for (i = 2; i < n; i++) d = d "/" p[i]; print d }' |
  sort --unique >differ.txt
grep --recursive --files-with-matches 'engraved again with page-breaking' "$new/build/logs" |
  sed "s#^$new/build/logs/##; s#\\.log\$##" | sort >again.txt || true
cat differ.txt
printf '\n== Pieces whose files differ although new did not engrave a score again\n'
comm -23 differ.txt again.txt | tee unexpected.txt
[[ ! -s unexpected.txt ]] || fail=1

# Slowest pieces of new, with their seconds in old
printf '\n== Slowest 15 pieces of new: seconds new old\n'
join -t $'\t' "$new.seconds" "$old.seconds" | sort -t $'\t' -k 2 -n -r | head -15 |
  awk -F '\t' '{ printf "%-50s %6s %6s\n", $1, $2, $3 }'

exit "$fail"
