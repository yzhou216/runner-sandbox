#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: compare.sh LIST NEW OLD OUT [THIRD]
#
# Summarizes the builds in NEW and OLD of the pieces of LIST with
# report.sh, into OUT/new and OUT/old, and compares them: status and
# warnings of each piece, the files of dist/ftp, the pages of each PDF,
# and the note events of each MIDI file.  Each PDF file whose bytes differ
# is rendered page by page at 50 dpi in grey with pdftoppm and its text
# taken with pdftotext, and the pages whose rendering differs are listed,
# with the lines of text that differ.  When THIRD, a third build, is
# given, each such PDF is also rendered from it and compared with NEW.
# Writes OUT/compare.txt and prints it.
#
# It needs python3, pdfinfo, pdftoppm, pdftotext, and sha256sum.

set -o errexit -o nounset -o pipefail

if (($# < 4 || $# > 5)); then
  printf 'Usage: compare.sh LIST NEW OLD OUT [THIRD]\n' >&2
  exit 2
fi
list=$1
new=$2
old=$3
out=$4
third=${5:-}
here=$(cd -- "$(dirname -- "$0")" && pwd)

bash "$here/report.sh" "$list" "$new" "$out/new"
bash "$here/report.sh" "$list" "$old" "$out/old"
if [[ -n $third ]]; then
  bash "$here/report.sh" "$list" "$third" "$out/third"
fi

# Pages of two PDF files whose 50 dpi renderings differ, and the number
# of lines of text that differ
render_diff() {
  local a=$1 b=$2 tmp pages=() page
  tmp=$(mktemp --directory)
  pdftoppm -r 50 -gray "$a" "$tmp/a"
  pdftoppm -r 50 -gray "$b" "$tmp/b"
  for page in "$tmp"/a-*.pgm; do
    page=${page##*/a-}
    if [[ ! -f $tmp/b-$page ]] || ! cmp --silent -- "$tmp/a-$page" "$tmp/b-$page"; then
      pages+=("$((10#${page%.pgm}))")
    fi
  done
  for page in "$tmp"/b-*.pgm; do
    page=${page##*/b-}
    [[ -f $tmp/a-$page ]] || pages+=("$((10#${page%.pgm}))")
  done
  pdftotext -layout "$a" "$tmp/a.txt"
  pdftotext -layout "$b" "$tmp/b.txt"
  printf 'rendering differs on pages: %s; text lines differ: %s\n' "${pages[*]:-none}" \
    "$(diff -- "$tmp/a.txt" "$tmp/b.txt" | grep --count '^[<>]' || true)"
  diff -- "$tmp/a.txt" "$tmp/b.txt" | grep '^[<>]' | head -n 6 | sed 's/^/    /' || true
  rm --recursive --force -- "$tmp"
}

{
  for part in status warnings outputs pages notes; do
    printf '=== %s: old (<) against new (>)\n' "$part"
    if diff -- "$out/old/$part.txt" "$out/new/$part.txt"; then
      printf 'same (%s lines)\n' "$(wc --lines <"$out/new/$part.txt")"
    fi
  done

  printf '=== bytes of each file under x/ (zip members unpacked)\n'
  join -j 2 -a 1 -a 2 -e none -o 0,1.1,2.1 \
    <(sort -k 2 "$out/old/sums.txt") <(sort -k 2 "$out/new/sums.txt") |
    awk '{ if ($2 == $3) same++; else if ($2 == "none") print "only new: " $1; else if ($3 == "none") print "only old: " $1; else print "differs: " $1 }
         END { print same + 0 " files the same" }' >"$out/bytes.txt"
  cat "$out/bytes.txt"

  printf '=== renderings of each PDF file that differs\n'
  sed --quiet 's/^differs: \(.*\.pdf\)$/\1/p' "$out/bytes.txt" | while IFS= read -r pdf; do
    printf '%s: old against new: ' "$pdf"
    render_diff "$out/old/x/$pdf" "$out/new/x/$pdf"
    if [[ -n $third && -f $out/third/x/$pdf ]]; then
      printf '%s: third against new: ' "$pdf"
      render_diff "$out/third/x/$pdf" "$out/new/x/$pdf"
    fi
  done
} 2>&1 | tee "$out/compare.txt"
