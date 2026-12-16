#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: compare.sh OLD NEW
#
# Compares MozartWA/KV130/k130 as the trees OLD and NEW engraved it: the
# notes of each MIDI file with midi-notes.py, the number of "cresc." texts
# in each A4 PDF, and the warnings that LilyPond gave.  Fails if the notes
# differ.

set -o errexit -o nounset -o pipefail

old=$1
new=$2
here=$(dirname -- "${BASH_SOURCE[0]}")
piece=MozartWA/KV130/k130
work=$(mktemp -d)
status=0

for tree in "$old" "$new"; do
  mkdir -p "$work/$tree/mid" "$work/$tree/pdf"
  unzip -q -o "$tree/dist/ftp/$piece/k130-mids.zip" -d "$work/$tree/mid"
  unzip -q -o "$tree/dist/ftp/$piece/k130-a4-pdfs.zip" -d "$work/$tree/pdf"
done

printf 'MIDI notes, %s against %s:\n' "$old" "$new"
for file in $(cd "$work/$old/mid" && ls); do
  if python3 -I "$here/midi-notes.py" "$work/$old/mid/$file" "$work/$new/mid/$file" >"$work/$file.txt"; then
    printf '  %s: same notes (%s)\n' "$file" "$(head -n 1 "$work/$file.txt")"
  else
    printf '  %s: DIFFERENT\n' "$file"
    sed 's/^/    /' "$work/$file.txt"
    status=1
  fi
done

printf '"cresc." texts in the A4 PDFs, %s and %s:\n' "$old" "$new"
for file in $(cd "$work/$old/pdf" && ls); do
  printf '  %s: %s %s\n' "$file" \
    "$(pdftotext "$work/$old/pdf/$file" - | grep -o 'cresc\.' | wc -l)" \
    "$(pdftotext "$work/$new/pdf/$file" - | grep -o 'cresc\.' | wc -l)"
done

for tree in "$old" "$new"; do
  printf 'Warnings of %s:\n' "$tree"
  grep 'warning' "$tree/build/logs/$piece.log" | sed -E 's#.*/ly/[^/]+/##' | sort | uniq -c | sed 's/^/  /' || true
done
exit "$status"
