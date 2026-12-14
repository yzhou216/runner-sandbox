#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: midi-compare.sh DIST OUT PIECE...
#
# Compares the notes of the MIDI files that the build wrote into
# DIST/ftp/PIECE with those that mutopiaproject.org publishes, NAME.mid or
# NAME-mids.zip, with midi-notes.py, file by file.  Writes OUT/midi.tsv
# with piece, file, and result (same, differ, or missing), and the output
# of midi-notes.py for each file that differs to OUT/midi-diff.txt.

set -o nounset -o pipefail

here=$(cd -- "$(dirname -- "$0")" && pwd)
dist=$1 out=$2
shift 2
mkdir -p "$out"
work=$(mktemp -d)
: >"$out/midi.tsv"
: >"$out/midi-diff.txt"
for piece in "$@"; do
  name=${piece##*/}
  pub=$work/pub/$piece new=$work/new/$piece
  mkdir -p "$pub" "$new"
  if curl --silent --fail --location --retry 3 -o "$pub/$name.mid" \
    "https://www.mutopiaproject.org/ftp/$piece/$name.mid"; then
    :
  elif curl --silent --fail --location --retry 3 -o "$work/pub.zip" \
    "https://www.mutopiaproject.org/ftp/$piece/$name-mids.zip"; then
    unzip -q -o -j -d "$pub" "$work/pub.zip"
  fi
  if [[ -f $dist/ftp/$piece/$name.mid ]]; then
    cp "$dist/ftp/$piece/$name.mid" "$new/"
  elif [[ -f $dist/ftp/$piece/$name-mids.zip ]]; then
    unzip -q -o -j -d "$new" "$dist/ftp/$piece/$name-mids.zip"
  fi
  mapfile -t names < <({ ls "$pub"; ls "$new"; } | sed 's/\.midi$/.mid/' | sort -u)
  if ((${#names[@]} == 0)); then
    printf '%s\t-\tmissing\n' "$piece" >>"$out/midi.tsv"
  fi
  for f in "${names[@]}"; do
    a=$pub/$f b=$new/$f
    [[ -f $a ]] || a=$pub/${f%.mid}.midi
    if [[ ! -f $a || ! -f $b ]]; then
      printf '%s\t%s\tmissing %s\n' "$piece" "$f" "$([[ -f $a ]] && printf new || printf published)" >>"$out/midi.tsv"
    elif python3 -I "$here/midi-notes.py" "$a" "$b" >"$work/cmp.txt" 2>&1; then
      printf '%s\t%s\tsame\n' "$piece" "$f" >>"$out/midi.tsv"
    else
      printf '%s\t%s\tdiffer\n' "$piece" "$f" >>"$out/midi.tsv"
      { printf '== %s/%s\n' "$piece" "$f"; cat "$work/cmp.txt"; } >>"$out/midi-diff.txt"
    fi
  done
done
cut -f3 "$out/midi.tsv" | sort | uniq --count
