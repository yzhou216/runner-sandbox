#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: fetch-published.sh LIST OUT
#
# Downloads the published MIDI of each piece of LIST from
# mutopiaproject.org into OUT/PIECE, as NAME.mid or NAME-mids.zip.

set -o errexit -o nounset -o pipefail

list=$1 out=$2
while IFS= read -r piece; do
  name=${piece##*/}
  mkdir -p -- "$out/$piece"
  for file in "$name.mid" "$name-mids.zip"; do
    if ! curl --silent --show-error --fail --location --retry 3 \
      --output "$out/$piece/$file" "https://www.mutopiaproject.org/ftp/$piece/$file" 2>/dev/null; then
      rm -f -- "${out:?}/${piece:?}/${file:?}"
    fi
  done
  printf '%s: %s\n' "$piece" "$(ls -- "$out/$piece" | tr '\n' ' ')"
done <"$list"
