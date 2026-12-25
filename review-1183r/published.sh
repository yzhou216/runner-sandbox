#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: published.sh PIECE OUT
#
# Fetches the published MIDI and PDF archives of ftp/PIECE from the
# Mutopia Project into OUT/midi, OUT/pdf/a4, and OUT/pdf/letter.
set -o errexit -o nounset -o pipefail -o xtrace
piece=$1 out=$2
name=${piece##*/}
url=https://www.mutopiaproject.org/ftp/$piece
mkdir --parents "$out/midi" "$out/pdf/a4" "$out/pdf/letter" "$out/zip"
curl --silent --show-error --fail --location "$url/" >"$out/index.html" || true
fetch() {
  curl --silent --show-error --fail --location --output "$out/zip/$1" "$url/$1"
}
if fetch "$name-mids.zip"; then
  unzip -q -o "$out/zip/$name-mids.zip" -d "$out/midi"
elif fetch "$name.mid"; then
  cp "$out/zip/$name.mid" "$out/midi/"
fi
for tag in a4 let; do
  dest=$out/pdf/${tag/let/letter}
  if fetch "$name-$tag-pdfs.zip"; then
    unzip -q -o "$out/zip/$name-$tag-pdfs.zip" -d "$dest"
  elif fetch "$name-$tag.pdf"; then
    cp "$out/zip/$name-$tag.pdf" "$dest/"
  fi
done
rm --recursive --force "$out/zip"
find "$out" -type f | sort
