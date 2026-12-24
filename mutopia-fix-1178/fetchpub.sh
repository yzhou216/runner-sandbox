#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: fetchpub.sh PIECE DIR
#
# Downloads the MIDI files and the zip files of MIDI files that
# mutopiaproject.org publishes for PIECE (a directory below ftp/) to DIR.
set -o errexit -o nounset -o pipefail
piece=$1 dir=$2
base=https://www.mutopiaproject.org/ftp/$piece/
mkdir -p -- "$dir"
curl --silent --show-error --fail --retry 3 "$base" >"$dir/index.html"
grep --only-matching --extended-regexp 'href="[^"?/]+\.(mid|midi|zip)"' "$dir/index.html" |
  sed 's/^href="//; s/"$//' | sort -u | grep --extended-regexp '\.(mid|midi)$|mid[^/]*\.zip$' |
  while IFS= read -r f; do
    curl --silent --show-error --fail --retry 3 --output "$dir/$f" "$base$f"
    echo "fetched $f"
  done
