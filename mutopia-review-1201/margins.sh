#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: margins.sh PIECES TREE...
#
# For each piece listed in the file PIECES and each paper size, prints one
# line per TREE (a directory with build/meta, build/logs, and dist/ftp):
# the status, the number of pages, the smallest distance in millimetres
# between the printed content and each edge of the page over all pages of
# all PDFs, the number of pages whose content touches an edge (within
# 0.5 mm, so cut off), and the number of layout warnings: "cannot find
# line breaking", "compressed" pages, and "over-full" pages.  LilyPond
# 2.26 prints with margins of 10 mm at the top and bottom and about 15 mm
# at the sides by default.

set -o errexit -o nounset -o pipefail

pieces=$1
shift
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT

meta_status() { grep -o -E '\(status \. [a-z]+\)' "$1/build/meta/$2.scm" 2>/dev/null | sed -E 's/.* ([a-z]+)\)/\1/' || echo missing; }
meta_file() { grep -o -E "\\($3 \\. \"[^\"]*\"\\)" "$1/build/meta/$2.scm" 2>/dev/null | sed -E 's/.*"([^"]*)".*/\1/' || true; }

# PDFs of KEY of PIECE in TREE, unzipped into DIR
extract() {
  local tree=$1 piece=$2 key=$3 dir=$4 file
  mkdir -p -- "$dir"
  file=$(meta_file "$tree" "$piece" "$key")
  [[ -n $file && -f $tree/dist/ftp/$piece/$file ]] || return 0
  if [[ $file == *.zip ]]; then
    unzip -q -o "$tree/dist/ftp/$piece/$file" -d "$dir"
  else
    cp -- "$tree/dist/ftp/$piece/$file" "$dir/"
  fi
}

# Page width, height, and content bounding box of every page under DIR
bounds() {
  local dir=$1 pdf
  find "$dir" -name '*.pdf' -print0 | sort -z | while IFS= read -r -d '' pdf; do
    paste -d ' ' \
      <(pdfinfo -f 1 -l 100000 "$pdf" | awk '/^Page +[0-9]+ size:/ { print $4, $6 }') \
      <(gs -q -dNOPAUSE -dBATCH -sDEVICE=bbox "$pdf" 2>&1 | awk '/HiResBoundingBox/ { print $2, $3, $4, $5 }')
  done
}

count() { grep -c -E "$1" "$2" 2>/dev/null || true; }

printf '%-58s %-6s %-4s %-7s %5s %6s %6s %6s %6s %4s %5s %5s %5s\n' \
  piece paper tree status pages top bottom left right cut break compr over
while IFS= read -r piece; do
  [[ -n $piece ]] || continue
  for key in a4 letter; do
    for tree in "$@"; do
      dir=$work/$(basename -- "$tree")/$piece/$key
      extract "$tree" "$piece" "$key" "$dir"
      log=$tree/build/logs/$piece.log
      bounds "$dir" | awk -v piece="$piece" -v key="$key" -v tree="$(basename -- "$tree")" \
        -v status="$(meta_status "$tree" "$piece")" \
        -v brk="$(count 'cannot find line breaking' "$log")" \
        -v compr="$(count 'has been compressed' "$log")" \
        -v over="$(count 'over-full page' "$log")" '
        function mm(pt) { return pt * 25.4 / 72 }
        NF == 6 {
          n++
          t = mm($2 - $6); b = mm($4); l = mm($3); r = mm($1 - $5)
          if (n == 1 || t < mt) mt = t
          if (n == 1 || b < mb) mb = b
          if (n == 1 || l < ml) ml = l
          if (n == 1 || r < mr) mr = r
          if (t < 0.5 || b < 0.5 || l < 0.5 || r < 0.5) cut++
        }
        END {
          if (n) printf "%-58s %-6s %-4s %-7s %5d %6.1f %6.1f %6.1f %6.1f %4d %5s %5s %5s\n", piece, key, tree, status, n, mt, mb, ml, mr, cut, brk, compr, over
          else printf "%-58s %-6s %-4s %-7s %5s\n", piece, key, tree, status, "-"
        }'
    done
  done
done <"$pieces"
