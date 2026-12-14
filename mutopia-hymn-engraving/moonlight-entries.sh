#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: moonlight-entries.sh PIECE OUT
#
# Engraves each .ly file of the -lys directory of PIECE on its own, after
# convert-ly in a scratch copy, as engrave-piece.sh does, so that a failure
# of one file does not hide the others.  moonlight1-*.ly is also engraved
# without its override-auto-beam-setting lines, and moonlight3-*.ly without
# its between-system-padding and between-system-space lines.  Prints the
# status and the errors of each, and writes the messages into OUT.

set -o errexit -o nounset -o pipefail

piece=$1
out=$2
mkdir -p -- "$out"

# One engraving of FILE, edited with the sed expression EXPR if not empty
engrave() {
  local tag=$1 file=$2 expr=$3 dir base status
  dir=$(mktemp -d)
  base=${file##*/}
  cp -- "$file" "$dir/$base"
  [[ -z $expr ]] || sed --in-place --regexp-extended "$expr" "$dir/$base"
  convert-ly --loglevel=WARN --edit "$dir/$base" </dev/null 2>"$out/$tag.log" || true
  if (cd -- "$dir" && lilypond --loglevel=WARNING -dno-point-and-click \
    --output="$dir/out" "$base" </dev/null) 2>>"$out/$tag.log"; then
    status=ok
  else
    status=failed
  fi
  printf '%s %s\n' "$status" "$tag"
  { grep --extended-regexp 'error:|Unbound' "$out/$tag.log" || true; } |
    sed --regexp-extended 's|^/[^:]*/||' | sort | uniq --count | sed 's/^/    /'
}

for file in "$piece"/*-lys/*.ly; do
  name=${file##*/}
  name=${name%.ly}
  engrave "$name" "$file" ''
  case $name in
  moonlight1-*)
    engrave "$name-without-auto-beam" "$file" '/override-auto-beam-setting/d'
    ;;
  moonlight3-*)
    engrave "$name-without-system-spacing" "$file" \
      '/^[[:space:]]*between-system-(padding|space) = #0\.1$/d'
    ;;
  esac
done
