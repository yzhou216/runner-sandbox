#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: midi-compare.sh DIST OUT PIECE...
#
# Compares the notes of the MIDI files that the build wrote into
# DIST/ftp/PIECE with those that mutopiaproject.org publishes, file by
# file, with midi-notes.py, and classifies the differences with
# midi-classify.py.  A published file X.mid pairs with X.mid of the build,
# or else with the first of X-a4*.mid and X-*.mid.  Writes OUT/midi.tsv with
# piece, published file, new file, and result (same, differ, or missing),
# OUT/midi-diff.txt with the classes of each difference, and copies the
# files to OUT/midi/{published,new}/PIECE.

set -o nounset -o pipefail

here=$(cd -- "$(dirname -- "$0")" && pwd)
. "$here/published.sh"
dist=$1 out=$2
shift 2
mkdir -p "$out"
: >"$out/midi.tsv"
: >"$out/midi-diff.txt"
for piece in "$@"; do
  pub=$out/midi/published/$piece new=$out/midi/new/$piece
  rm -rf "$pub" "$new"
  mkdir -p "$pub" "$new"
  published_fetch "$piece" '(\.midi?|-mids\.zip)$' "$pub"
  for f in "$dist/ftp/$piece"/*.mid "$dist/ftp/$piece"/*-mids.zip; do
    [[ -f $f ]] || continue
    if [[ $f == *.zip ]]; then unzip -q -o -j -d "$new" "$f"; else cp "$f" "$new/"; fi
  done
  mapfile -t pubs < <(cd "$pub" && ls | grep -E '\.midi?$')
  if ((${#pubs[@]} == 0)); then
    printf '%s\t-\t-\tmissing published\n' "$piece" >>"$out/midi.tsv"
    continue
  fi
  for p in "${pubs[@]}"; do
    b=${p%.mid}
    b=${b%.midi}
    n=
    for cand in "$b.mid" $(cd "$new" && ls "$b"-a4*.mid "$b"-*.mid 2>/dev/null); do
      if [[ -f $new/$cand ]]; then n=$cand; break; fi
    done
    if [[ -z $n && ${#pubs[@]} == 1 && $(ls "$new" | wc -l) == 1 ]]; then
      n=$(ls "$new")
    fi
    if [[ -z $n ]]; then
      printf '%s\t%s\t-\tmissing new\n' "$piece" "$p" >>"$out/midi.tsv"
    elif python3 -I "$here/midi-notes.py" "$pub/$p" "$new/$n" >/dev/null 2>&1; then
      printf '%s\t%s\t%s\tsame\n' "$piece" "$p" "$n" >>"$out/midi.tsv"
    else
      printf '%s\t%s\t%s\tdiffer\n' "$piece" "$p" "$n" >>"$out/midi.tsv"
      {
        printf '== %s: %s and %s\n' "$piece" "$p" "$n"
        python3 -I "$here/midi-notes.py" "$pub/$p" "$new/$n" | head -n 2
        python3 -I "$here/midi-classify.py" "$pub/$p" "$new/$n"
      } >>"$out/midi-diff.txt" 2>&1
    fi
  done
done
cut -f4 "$out/midi.tsv" | sort | uniq --count
