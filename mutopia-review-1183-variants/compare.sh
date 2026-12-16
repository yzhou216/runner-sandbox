#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: compare.sh PIECE BASE VARIANT...
#
# Compares PIECE as each VARIANT engraved it with BASE: the notes of each
# MIDI file with ../mutopia-review-1183/midi-notes.py (pitches and onsets),
# the page count of each PDF, and the warnings placed by the workflow.
# Reads results-NAME-TREE/results.tar, where NAME is the last component of
# PIECE.  Fails if the notes differ.

set -o errexit -o nounset -o pipefail

piece=$1
base=$2
shift 2
name=${piece##*/}
here=$(dirname -- "${BASH_SOURCE[0]}")
work=$(mktemp -d)
status=0

for tree in "$base" "$@"; do
  mkdir -p "$work/$tree/x" "$work/$tree/mid" "$work/$tree/a4" "$work/$tree/let"
  tar --extract --file="results-$name-$tree/results.tar" --directory="$work/$tree/x"
  unzip -q -o "$work/$tree/x/dist/ftp/$piece/$name-mids.zip" -d "$work/$tree/mid"
  unzip -q -o "$work/$tree/x/dist/ftp/$piece/$name-a4-pdfs.zip" -d "$work/$tree/a4"
  unzip -q -o "$work/$tree/x/dist/ftp/$piece/$name-let-pdfs.zip" -d "$work/$tree/let"
done

printf '%s\n' "$piece"
for tree in "$base" "$@"; do
  printf 'Warnings of %s:\n' "$tree"
  sed 's/^/  /' "$work/$tree/x/logs/warnings.txt"
done

for tree in "$@"; do
  printf 'MIDI notes, %s against %s:\n' "$base" "$tree"
  for file in $(cd "$work/$base/mid" && find . -name '*.mid' | sort); do
    if python3 -I "$here/../mutopia-review-1183/midi-notes.py" "$work/$base/mid/$file" "$work/$tree/mid/$file" >"$work/notes.txt"; then
      printf '  %s: same notes (%s)\n' "$file" "$(head -n 1 "$work/notes.txt")"
    else
      printf '  %s: DIFFERENT\n' "$file"
      sed 's/^/    /' "$work/notes.txt"
      status=1
    fi
  done
done

printf 'Pages of the PDFs, %s' "$base"
printf ' %s' "$@"
printf ':\n'
for paper in a4 let; do
  for file in $(cd "$work/$base/$paper" && find . -name '*.pdf' | sort); do
    printf '  %s %s:' "$paper" "$file"
    for tree in "$base" "$@"; do
      printf ' %s' "$(pdfinfo "$work/$tree/$paper/$file" | awk '/^Pages:/ { print $2 }')"
    done
    printf '\n'
  done
done
exit "$status"
