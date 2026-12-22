#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: compare-bytes.sh PIECES BEFORE AFTER OUT
#
# For each piece of the file PIECES, compares each MIDI file in
# BEFORE/ftp/PIECE byte for byte with the file of the same name in
# AFTER/ftp/PIECE, both dist directories of the build, and writes one line
# per file to OUT/bytes.tsv (piece, file, result).  It fails if a file
# differs or is missing on one side.
set -o errexit -o nounset -o pipefail

pieces=$1 before=$2 after=$3 out=$4
mkdir -p -- "$out"
: >"$out/bytes.tsv"
status=0

unzip_to() {
  python3 -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$1" "$2"
}

# MIDI files of one piece of a dist directory, unzipped into a directory
extract() {
  local dist=$1 piece=$2 to=$3 name=${2##*/}
  mkdir -p -- "$to"
  if [[ -f $dist/ftp/$piece/$name.mid ]]; then
    cp -- "$dist/ftp/$piece/$name.mid" "$to/"
  elif [[ -f $dist/ftp/$piece/$name-mids.zip ]]; then
    unzip_to "$dist/ftp/$piece/$name-mids.zip" "$to"
  fi
}

while IFS= read -r piece; do
  old=$out/before/$piece new=$out/after/$piece
  extract "$before" "$piece" "$old"
  extract "$after" "$piece" "$new"
  while IFS= read -r file; do
    if [[ ! -f $old/$file ]]; then
      result='only after' status=1
    elif [[ ! -f $new/$file ]]; then
      result='only before' status=1
    elif cmp --quiet -- "$old/$file" "$new/$file"; then
      result=identical
    else
      result=differ status=1
    fi
    printf '%s\t%s\t%s\n' "$piece" "$file" "$result" | tee -a "$out/bytes.tsv"
  done < <({ ls -- "$old"; ls -- "$new"; } | LC_ALL=C sort -u)
done <"$pieces"
exit "$status"
