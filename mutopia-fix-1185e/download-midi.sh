#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: download-midi.sh LIST OUT
#
# Downloads the MIDI that mutopiaproject.org publishes for each piece of
# LIST, NAME.mid or NAME-mids.zip, into OUT/PIECE/.  Fails when a piece has
# neither.

set -o errexit -o nounset -o pipefail

list=$1 out=$2
status=0
while IFS= read -r piece; do
  name=${piece##*/}
  mkdir -p -- "$out/$piece"
  found=false
  for file in "$name.mid" "$name-mids.zip"; do
    if curl --silent --fail --location --retry 3 \
      --output "$out/$piece/$file" "https://www.mutopiaproject.org/ftp/$piece/$file"; then
      found=true
    else
      rm -f -- "$out/$piece/$file"
    fi
  done
  if [[ $found == false ]]; then
    printf 'no published MIDI for %s\n' "$piece" >&2
    status=1
  fi
done <"$list"
exit "$status"
