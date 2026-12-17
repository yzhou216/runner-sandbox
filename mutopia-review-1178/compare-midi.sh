#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: compare-midi.sh LIST MUTOPIA OUT
#
# Compares the notes of the MIDI files of each piece of LIST, as the build
# in MUTOPIA wrote them to dist/ftp, with the MIDI files that
# mutopiaproject.org publishes for the piece, using midi-notes.py beside
# this script.  A published file is paired with the new file of the same
# name.  A piece published with one NAME.mid and engraved into several
# files has it compared with each of them.  It writes one line per piece to
# OUT/midi.tsv (piece, result, details) and the output of each comparison
# to OUT/midi/PIECE.txt, and fails unless every piece has the same notes.

set -o errexit -o nounset -o pipefail

if (($# != 3)); then
  printf 'Usage: compare-midi.sh LIST MUTOPIA OUT\n' >&2
  exit 2
fi
list=$1
mutopia=$2
out=$3
here=$(cd -- "$(dirname -- "$0")" && pwd)
site=https://www.mutopiaproject.org/ftp

mkdir -p -- "$out/midi" "$out/published" "$out/new"
: >"$out/midi.tsv"

# Files of a .mid or of a -mids.zip into a directory, as NAME.mid files
unpack() {
  local file=$1 dir=$2
  mkdir -p -- "$dir"
  case $file in
    *.zip) python3 -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$file" "$dir" ;;
    *) cp -- "$file" "$dir/" ;;
  esac
  find "$dir" -type f -name '*.midi' -exec sh -c 'mv -- "$1" "${1%.midi}.mid"' sh {} \;
}

same=0
total=0
while IFS= read -r piece; do
  [[ -n $piece ]] || continue
  total=$((total + 1))
  name=${piece##*/}
  meta=$mutopia/build/meta/$piece.json
  report=$out/midi/$piece.txt
  mkdir -p -- "$(dirname -- "$report")"
  : >"$report"
  if [[ -f $mutopia/build/meta/$piece.scm ]]; then
    # Metadata of the tooling from 00955a7d7 on, an association list
    meta=$mutopia/build/meta/$piece.scm
    status=$(sed --quiet 's/^ (status \. \([a-z]*\))$/\1/p' "$meta")
    midi=$(grep --only-matching '(midi \. "[^"]*")' "$meta" | sed 's/^(midi \. "\(.*\)")$/\1/' || true)
  else
    status=$(jq --raw-output '.status // "missing"' "$meta" 2>/dev/null || printf 'missing')
    midi=$(jq --raw-output '.files.midi // ""' "$meta" 2>/dev/null || true)
  fi
  if [[ $status != ok ]]; then
    printf '%s\tnot engraved\t%s\n' "$piece" "$status" >>"$out/midi.tsv"
    continue
  fi
  if [[ -z $midi ]]; then
    printf '%s\tno new MIDI\t\n' "$piece" >>"$out/midi.tsv"
    continue
  fi
  new=$out/new/$piece
  unpack "$mutopia/dist/ftp/$piece/$midi" "$new"

  pub=$out/published/$piece
  mkdir -p -- "$pub/files"
  for file in "$name.mid" "$name-mids.zip"; do
    if curl --silent --fail --location --retry 3 --max-time 120 \
      --output "$pub/$file" "$site/$piece/$file"; then
      unpack "$pub/$file" "$pub/files"
    else
      rm -f -- "${pub:?}/${file:?}"
    fi
  done

  mapfile -t published < <(find "$pub/files" -type f -name '*.mid' | LC_ALL=C sort)
  mapfile -t engraved < <(find "$new" -type f -name '*.mid' | LC_ALL=C sort)
  if ((${#published[@]} == 0)); then
    printf '%s\tno published MIDI\t\n' "$piece" >>"$out/midi.tsv"
    continue
  fi

  result=same
  details=()
  for old in "${published[@]}"; do
    base=${old##*/}
    if [[ -f $new/$base ]]; then
      candidates=("$new/$base")
    elif ((${#published[@]} == 1)); then
      candidates=("${engraved[@]}")
    else
      candidates=()
    fi
    if ((${#candidates[@]} == 0)); then
      result=different
      details+=("$base: no new file")
      continue
    fi
    match=
    best=
    for candidate in "${candidates[@]}"; do
      printf '== %s against %s\n' "$base" "${candidate#"$new"/}" >>"$report"
      if python3 -I "$here/midi-notes.py" "$old" "$candidate" >>"$report" 2>&1; then
        match=${candidate#"$new"/}
        break
      fi
      best=${best:-${candidate#"$new"/}}
    done
    if [[ -n $match ]]; then
      details+=("$base=$match")
    else
      result=different
      details+=("$base!=$best")
    fi
  done
  [[ $result == same ]] && same=$((same + 1))
  printf '%s\t%s\t%s\n' "$piece" "$result" "${details[*]}" >>"$out/midi.tsv"
done <"$list"

printf '%s of %s pieces have the same notes as the published MIDI\n' "$same" "$total" | tee "$out/midi-summary.txt"
cut --fields=2 "$out/midi.tsv" | sort | uniq --count | tee --append "$out/midi-summary.txt"
((same == total))
