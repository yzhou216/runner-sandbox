#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: compare.sh BASE VARIANT...
#
# Compares VivaldiA/O3/vivaldi-o3 as each VARIANT engraved it with BASE:
# the notes of each MIDI file with ../mutopia-review-1183/midi-notes.py,
# the page count of each PDF, and the warnings placed by the workflow.
# Fails if the notes differ.

set -o errexit -o nounset -o pipefail

base=$1
shift
here=$(dirname -- "${BASH_SOURCE[0]}")
piece=VivaldiA/O3/vivaldi-o3
work=$(mktemp -d)
status=0

for tree in "$base" "$@"; do
  mkdir -p "$work/$tree/x" "$work/$tree/mid" "$work/$tree/a4" "$work/$tree/let"
  tar --extract --file="results-$tree/results.tar" --directory="$work/$tree/x"
  unzip -q -o "$work/$tree/x/dist/ftp/$piece/vivaldi-o3-mids.zip" -d "$work/$tree/mid"
  unzip -q -o "$work/$tree/x/dist/ftp/$piece/vivaldi-o3-a4-pdfs.zip" -d "$work/$tree/a4"
  unzip -q -o "$work/$tree/x/dist/ftp/$piece/vivaldi-o3-let-pdfs.zip" -d "$work/$tree/let"
done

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

printf 'Pages of the scores, %s' "$base"
printf ' %s' "$@"
printf ':\n'
for paper in a4 let; do
  for file in $(cd "$work/$base/$paper" && find . -name 'score.pdf' | sort); do
    printf '  %s %s:' "$paper" "$file"
    for tree in "$base" "$@"; do
      printf ' %s' "$(pdfinfo "$work/$tree/$paper/$file" | awk '/^Pages:/ { print $2 }')"
    done
    printf '\n'
  done
done
exit "$status"
