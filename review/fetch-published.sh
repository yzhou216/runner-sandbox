#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: fetch-published.sh PIECE DIR
#
# Downloads the published PDFs, MIDI files, and preview of PIECE from the
# Mutopia Project into DIR/raw and unpacks them into DIR/pdf/a4,
# DIR/pdf/let, and DIR/mid.

set -o errexit -o nounset -o pipefail
piece=$1 dir=$2
url=https://www.mutopiaproject.org/ftp/$piece/
mkdir --parents -- "$dir/raw" "$dir/pdf/a4" "$dir/pdf/let" "$dir/mid"
curl --fail --silent --show-error --location --retry 3 "$url" --output "$dir/index.html"
grep --only-matching --extended-regexp 'href="[^"]+"' "$dir/index.html" |
  sed 's/^href="//; s/"$//' |
  grep --extended-regexp '\.(zip|mid|pdf|png|svg)$' |
  grep --invert-match --extended-regexp -- '-lys\.zip$|\.ly$' |
  sort --unique >"$dir/files.txt" || true
while IFS= read -r f; do
  curl --fail --silent --show-error --location --retry 3 "$url$f" --output "$dir/raw/$(basename -- "$f")"
done <"$dir/files.txt"
shopt -s nullglob
for f in "$dir"/raw/*-a4-pdfs.zip; do unzip -q -o "$f" -d "$dir/pdf/a4"; done
for f in "$dir"/raw/*-let-pdfs.zip; do unzip -q -o "$f" -d "$dir/pdf/let"; done
for f in "$dir"/raw/*-mids.zip; do unzip -q -o "$f" -d "$dir/mid"; done
for f in "$dir"/raw/*-a4.pdf; do cp -- "$f" "$dir/pdf/a4/"; done
for f in "$dir"/raw/*-let.pdf; do cp -- "$f" "$dir/pdf/let/"; done
for f in "$dir"/raw/*.mid; do cp -- "$f" "$dir/mid/"; done
