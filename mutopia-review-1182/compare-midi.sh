#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: compare-midi.sh LIST OUT
#
# Run at the root of a build of MutopiaProject.  For each piece of LIST,
# fetches the MIDI that mutopiaproject.org publishes, NAME.mid or
# NAME-mids.zip, and compares the notes of each of its files with the file
# of the same name in dist/ftp with midi-notes.py.  Writes OUT/midi.tsv
# (piece, file, status of the piece, result) and the comparisons to
# OUT/notes/, and prints a summary.

set -o errexit -o nounset -o pipefail

here=$(cd -- "$(dirname -- "$0")" && pwd)
list=$1 out=$2
mkdir -p -- "$out/notes"
: >"$out/midi.tsv"

unpack() {
  python3 -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$1" "$2"
}

# Status of a piece in a build: ok or failed from its metadata, which
# build/meta/PIECE.scm holds since the tooling at e0407b29e and
# build/meta/PIECE.json before, or missing
status_of() {
  local meta=$1/build/meta/$2
  if [[ -f $meta.scm ]]; then
    grep --quiet --line-regexp ' (status . ok)' "$meta.scm" && printf ok || printf failed
  elif [[ -f $meta.json ]]; then
    jq --raw-output .status "$meta.json"
  else
    printf missing
  fi
}

while IFS= read -r piece; do
  name=${piece##*/}
  status=$(status_of . "$piece")
  pub=$out/published/$piece new=$out/new/$piece
  mkdir -p -- "$pub" "$new" "$out/notes/$piece"
  url=https://www.mutopiaproject.org/ftp/$piece/$name
  if curl --silent --fail --location --output "$pub/$name.mid" "$url.mid"; then
    :
  else
    rm -f -- "$pub/$name.mid"
    curl --silent --fail --location --output "$out/pub.zip" "$url-mids.zip"
    unpack "$out/pub.zip" "$pub"
    rm -f -- "$out/pub.zip"
  fi
  if [[ $status == ok ]]; then
    if [[ -f dist/ftp/$piece/$name.mid ]]; then
      cp -- "dist/ftp/$piece/$name.mid" "$new/"
    elif [[ -f dist/ftp/$piece/$name-mids.zip ]]; then
      unpack "dist/ftp/$piece/$name-mids.zip" "$new"
    fi
  fi
  while IFS= read -r file; do
    if [[ $status != ok ]]; then
      result=not-engraved
    elif [[ ! -f $new/$file ]]; then
      result=only-published
    elif [[ ! -f $pub/$file ]]; then
      result=only-new
    elif python3 -I "$here/midi-notes.py" "$pub/$file" "$new/$file" >"$out/notes/$piece/$file.txt"; then
      result=same
    else
      result=different
    fi
    printf '%s\t%s\t%s\t%s\n' "$piece" "$file" "$status" "$result" >>"$out/midi.tsv"
  done < <({ ls -- "$pub"; ls -- "$new"; } | sort -u)
done <"$list"

column --table --separator=$'\t' "$out/midi.tsv"
printf '\npieces with the same notes in every file: '
awk -F'\t' '{ n[$1]; if ($4 != "same") bad[$1] } END { c = 0; for (p in n) if (!(p in bad)) c++; print c " of " length(n) }' "$out/midi.tsv"
