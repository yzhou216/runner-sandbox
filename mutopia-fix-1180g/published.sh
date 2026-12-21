#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: compare.sh PIECES DIST OUT
#
# For each piece of the file PIECES, compares the notes of each MIDI file
# that the build wrote to DIST/ftp/PIECE with the MIDI file of the same name
# that mutopiaproject.org publishes, with midi-notes.py, and writes one line
# per file to OUT/midi.tsv (piece, file, result) and the full comparison to
# OUT/diff/PIECE/FILE.txt.  A published NAME-all.mid or NAME-all-N.mid is
# compared as NAME.mid or NAME-N.mid, the names of the files of a score
# NAME-all.ly renamed NAME.ly, each listed in OUT/renamed.tsv.
set -o errexit -o nounset -o pipefail

here=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
pieces=$1 dist=$2 out=$3
mkdir -p -- "$out"
: >"$out/midi.tsv"

unzip_to() {
  python3 -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$1" "$2"
}

while IFS= read -r piece; do
  name=${piece##*/}
  pub=$out/published/$piece new=$out/engraved/$piece diff=$out/diff/$piece
  mkdir -p -- "$pub" "$new" "$diff"
  url=https://www.mutopiaproject.org/ftp/$piece
  if curl --silent --fail --location --retry 3 --output "$pub/$name.mid" "$url/$name.mid"; then
    :
  elif curl --silent --fail --location --retry 3 --output "$pub/mids.zip" "$url/$name-mids.zip"; then
    unzip_to "$pub/mids.zip" "$pub" && rm -- "$pub/mids.zip"
  fi
  if [[ -f $dist/ftp/$piece/$name.mid ]]; then
    cp -- "$dist/ftp/$piece/$name.mid" "$new/"
  elif [[ -f $dist/ftp/$piece/$name-mids.zip ]]; then
    unzip_to "$dist/ftp/$piece/$name-mids.zip" "$new"
  fi
  # Published MIDI of a score NAME-all.ly, as of the whole cycle of
  # pictures-at-an-exhibition, compared as that of NAME.ly, its new name
  for file in "$pub/$name"-all.mid "$pub/$name"-all-*.mid; do
    [[ -f $file ]] || continue
    to=${file##*/}
    to=$name${to#"$name"-all}
    printf '%s\tpublished %s compared as %s\n' "$piece" "${file##*/}" "$to" | tee -a "$out/renamed.tsv"
    mv -- "$file" "$pub/$to"
  done
  while IFS= read -r file; do
    if [[ ! -f $pub/$file ]]; then
      result='not published'
    elif [[ ! -f $new/$file ]]; then
      result='not engraved'
    elif python3 -I "$here/midi-notes.py" "$pub/$file" "$new/$file" >"$diff/$file.txt"; then
      result=same
    else
      result=$(sed -n '2s/^only in [^:]*: \([0-9]*\), only in [^:]*: \([0-9]*\)$/differ: \1 only published, \2 only engraved/p' "$diff/$file.txt")
      ! grep -q '^every difference' "$diff/$file.txt" || result="$result, octave shifts"
    fi
    printf '%s\t%s\t%s\n' "$piece" "$file" "$result" | tee -a "$out/midi.tsv"
  done < <({ ls -- "$pub"; ls -- "$new"; } | LC_ALL=C sort -u)
done <"$pieces"
