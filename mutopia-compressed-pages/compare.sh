#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: compare.sh OLD NEW [--retry]
#
# Compares two builds of every piece, each the shards of collect.sh
# extracted into one directory: the status of each piece, the compressed
# pages and the padding of each score engraved again, the pages of the
# PDFs, the seconds that the pieces took, and the checksums of the
# published files.  With --retry, NEW is OLD with the retry for
# compressed pages, and the comparison fails if a piece engraves in one
# build only, or if the files of a piece that NEW did not engrave again
# differ.  It writes the lists that it summarizes to OLD-NEW/.

set -o errexit -o nounset -o pipefail
export LC_ALL=C

old=$1
new=$2
retry=${3:-}
out=$old-$new
fail=0
mkdir -p "$out"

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

# Pages of each piece in DIR, as lines of the piece and its A4 and letter
# pages
pages() {
  local dir=$1
  cat "$dir"/results/pages-*.txt | awk -F '\t' '
    {
      path = $1
      sub(/:.*/, "", path)
      n = split(path, p, "/")
      piece = p[1]
      for (i = 2; i < n; i++) piece = piece "/" p[i]
      pieces[piece] = 1
      if (p[n] ~ /-let(-pdfs\.zip|\.pdf)$/) let[piece] += $2
      else a4[piece] += $2
    }
    END { for (piece in pieces) printf "%s\t%d\t%d\n", piece, a4[piece], let[piece] }' | sort
}

for tree in "$old" "$new"; do
  field "$tree" status >"$out/$tree.status"
  field "$tree" seconds >"$out/$tree.seconds"
  field "$tree" warnings >"$out/$tree.warnings"
  compressed "$tree" >"$out/$tree.compressed"
  pages "$tree" >"$out/$tree.pages"
  cat "$tree"/results/sums-*.txt | sort -k 2,2 >"$out/$tree.sums"
done

printf '== %s against %s\n\n== Pieces\n' "$new" "$old"
for tree in "$old" "$new"; do
  printf '%s: %d pieces, %d ok, %d failed, %d seconds, %d warnings, %d compressed pages in %d pieces, %d A4 and %d letter pages\n' "$tree" \
    "$(wc -l <"$out/$tree.status")" \
    "$(awk -F '\t' '$2 == "ok"' "$out/$tree.status" | wc -l)" \
    "$(awk -F '\t' '$2 == "failed"' "$out/$tree.status" | wc -l)" \
    "$(awk -F '\t' '{ s += $2 } END { print s + 0 }' "$out/$tree.seconds")" \
    "$(awk -F '\t' '{ s += $2 } END { print s + 0 }' "$out/$tree.warnings")" \
    "$(awk -F '\t' '{ s += $2 } END { print s + 0 }' "$out/$tree.compressed")" \
    "$(awk -F '\t' '$2 > 0' "$out/$tree.compressed" | wc -l)" \
    "$(awk -F '\t' '{ s += $2 } END { print s + 0 }' "$out/$tree.pages")" \
    "$(awk -F '\t' '{ s += $3 } END { print s + 0 }' "$out/$tree.pages")"
done

printf '\n== Status that differs\n'
if ! diff "$out/$old.status" "$out/$new.status"; then
  [[ $retry != --retry ]] || fail=1
fi

printf '\n== Pieces with compressed pages or scores engraved again: compressed pages %s %s, seconds %s %s, padding of each score in %s\n' \
  "$old" "$new" "$old" "$new" "$new"
join -t $'\t' "$out/$old.compressed" "$out/$new.compressed" |
  join -t $'\t' - "$out/$old.seconds" | join -t $'\t' - "$out/$new.seconds" |
  while IFS=$'\t' read -r piece c_old c_new s_old s_new; do
    again=$(sed --quiet 's/^\(.*\): engraved again with page-breaking-system-system-spacing\.padding = \([0-9]*\) .*/[\1: \2]/p' \
      "$new/build/logs/$piece.log" | tr '\n' ' ')
    if ((c_old > 0 || c_new > 0)) || [[ -n $again ]]; then
      printf '%-50s %3s %3s %6s %6s  %s\n' "$piece" "$c_old" "$c_new" "$s_old" "$s_new" "$again"
    fi
  done | tee "$out/compressed.txt"

printf '\n== Pieces whose pages differ: A4 %s %s, letter %s %s\n' "$old" "$new" "$old" "$new"
join -t $'\t' "$out/$old.pages" "$out/$new.pages" |
  awk -F '\t' '$2 != $4 || $3 != $5 { printf "%-50s %4d %4d  %4d %4d\n", $1, $2, $4, $3, $5 }' |
  tee "$out/pages.txt"
printf '%d pieces, A4 pages %d to %d, letter pages %d to %d\n' "$(wc -l <"$out/pages.txt")" \
  "$(awk '{ s += $2 } END { print s + 0 }' "$out/pages.txt")" \
  "$(awk '{ s += $3 } END { print s + 0 }' "$out/pages.txt")" \
  "$(awk '{ s += $4 } END { print s + 0 }' "$out/pages.txt")" \
  "$(awk '{ s += $5 } END { print s + 0 }' "$out/pages.txt")"

# Pieces of each published file that differs
join -1 2 -2 2 -a 1 -a 2 -e none -o 0,1.1,2.1 "$out/$old.sums" "$out/$new.sums" |
  awk '$2 != $3 { sub(/^\.\//, "", $1); n = split($1, p, "/"); d = p[1]; for (i = 2; i < n; i++) d = d "/" p[i]; print d }' |
  sort --unique >"$out/differ.txt"
printf '\n== %d pieces whose published files differ, listed in %s/differ.txt\n' "$(wc -l <"$out/differ.txt")" "$out"

if [[ $retry == --retry ]]; then
  grep --recursive --files-with-matches 'engraved again with page-breaking' "$new/build/logs" |
    sed "s#^$new/build/logs/##; s#\\.log\$##" | sort >"$out/again.txt" || true
  printf '\n== Pieces whose files differ although %s did not engrave a score again\n' "$new"
  comm -23 "$out/differ.txt" "$out/again.txt" | tee "$out/unexpected.txt"
  [[ ! -s $out/unexpected.txt ]] || fail=1
fi

# Slowest pieces of new, with their seconds in old
printf '\n== Slowest 15 pieces of %s: seconds %s %s\n' "$new" "$new" "$old"
join -t $'\t' "$out/$new.seconds" "$out/$old.seconds" | sort -t $'\t' -k 2 -n -r |
  awk -F '\t' 'NR <= 15 { printf "%-50s %6s %6s\n", $1, $2, $3 }'

exit "$fail"
