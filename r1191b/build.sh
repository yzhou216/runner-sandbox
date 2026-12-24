#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: build.sh REPO PIECE OUT
# Engraves PIECE (relative to ftp/) in REPO with the build of the
# repository, into OUT/dist and OUT/build, and writes OUT/files.tsv (each
# published file and each member of its zips with its SHA-256 and, for a
# PDF, its pages and page size), OUT/log.txt, OUT/meta.scm, and
# OUT/warnings.txt (the counted messages of the log).
set -o errexit -o nounset -o pipefail
repo=$1 piece=$2 out=$3
mkdir --parents "$out"
out=$(cd "$out" && pwd)
start=$(date +%s)
(cd "$repo" && nix develop --command make pieces PIECES_UNDER="ftp/$piece" \
  DIST="$out/dist" BUILD="$out/build" SOURCE_URL=) >"$out/make.txt" 2>&1 || echo "make failed: $?" >>"$out/make.txt"
echo "seconds $(($(date +%s) - start))" >>"$out/make.txt"
cp "$out/build/logs/$piece.log" "$out/log.txt" 2>/dev/null || echo "no log" >"$out/log.txt"
cp "$out/build/meta/$piece.scm" "$out/meta.scm" 2>/dev/null || echo "no meta" >"$out/meta.scm"
: >"$out/files.tsv"
d=$out/dist/ftp/$piece
if [[ -d $d ]]; then
  tmp=$(mktemp --directory)
  while IFS= read -r f; do
    rel=${f#"$d"/}
    printf '%s\t%s\t%s\n' "$rel" "$(sha256sum <"$f" | cut --delimiter=' ' --fields=1)" "$(stat --format=%s "$f")" >>"$out/files.tsv"
    if [[ $f == *.zip ]]; then
      rm --recursive --force "${tmp:?}/z" && mkdir "$tmp/z"
      unzip -q "$f" -d "$tmp/z"
      while IFS= read -r m; do
        info=
        if [[ $m == *.pdf ]]; then
          info=$(pdfinfo "$m" | awk '/^Pages:/ {p=$2} /^Page size:/ {s=$3"x"$5} END {print p" pages "s}')
        fi
        printf '%s:%s\t%s\t%s\t%s\n' "$rel" "${m#"$tmp"/z/}" "$(sha256sum <"$m" | cut --delimiter=' ' --fields=1)" "$(stat --format=%s "$m")" "$info" >>"$out/files.tsv"
      done < <(find "$tmp/z" -type f | LC_ALL=C sort)
    elif [[ $f == *.pdf ]]; then
      info=$(pdfinfo "$f" | awk '/^Pages:/ {p=$2} /^Page size:/ {s=$3"x"$5} END {print p" pages "s}')
      printf '%s:\t-\t-\t%s\n' "$rel" "$info" >>"$out/files.tsv"
    fi
  done < <(find "$d" -type f | LC_ALL=C sort)
  rm --recursive --force "${tmp:?}"
fi
grep --extended-regexp 'warning|error|programming' "$out/log.txt" | sed --regexp-extended 's/^[^ ]*:[0-9]+:[0-9]+: //' |
  sort | uniq --count | sort --reverse --numeric-sort >"$out/warnings.txt" || true
rm --recursive --force "${out:?}/dist" "${out:?}/build/stamps"
