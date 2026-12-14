#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: new-dump.sh MUTOPIA OUT PIECE...
#
# Engraves each entry of each piece of the checkout MUTOPIA with the
# LilyPond on the PATH and beamdump-new.ly as -dinclude-settings, and
# writes its beams to OUT/beams/PIECE/ENTRY.beams and its messages to
# OUT/logs/PIECE/ENTRY.log.  A piece with files of an older series is
# converted first in a scratch copy, as engrave-piece.sh does.  Runs the
# pieces in parallel, as many as there are processors.

set -o nounset -o pipefail

here=$(cd -- "$(dirname -- "$0")" && pwd)
mutopia=$1 out=$2
shift 2
mkdir -p "$out/beams" "$out/logs"
work=$(mktemp -d)
export here mutopia out work

one() {
  . "$here/common.sh"
  local piece=$1 name=${1##*/} dir file v from lowest status=ok entry rel base
  dir=$work/$piece
  mkdir -p "$(dirname "$dir")"
  cp -r "$mutopia/ftp/$piece" "$dir"
  lowest=$(lowest_of "$dir")
  while IFS= read -r file; do
    v=$(version_of "$file")
    from=()
    if [[ -z $v ]]; then v=$lowest; from=(--from="$lowest" --no-version); fi
    if [[ $(series_of "$v") != 2.26 ]]; then
      convert-ly --loglevel=WARN --edit "${from[@]}" "$file" </dev/null 2>>"$work/$name.convert.log" || status=convert-failed
    fi
  done < <(sources_under "$dir")
  mapfile -t entries < <(entries_of "$dir")
  for entry in "${entries[@]}"; do
    rel=${entry#"$dir"/}
    base=${entry##*/}
    mkdir -p "$out/beams/$piece/$(dirname "$rel")" "$out/logs/$piece/$(dirname "$rel")" "$work/out/$piece"
    if ! (cd "${entry%/*}" && timeout 1800 lilypond -dno-point-and-click \
      -dinclude-settings="$here/beamdump-new.ly" \
      --output="$work/out/$piece/${base%.ly}" "$base" </dev/null) >"$out/logs/$piece/$rel.log" 2>&1; then
      status=failed
    fi
    grep '^BEAMDUMP' "$out/logs/$piece/$rel.log" | sed 's/^BEAMDUMP *//' >"$out/beams/$piece/$rel.beams"
    sed -i '/^BEAMDUMP/d' "$out/logs/$piece/$rel.log"
  done
  printf '%s\t%s\t%s\n' "$piece" "$status" "$(find "$out/beams/$piece" -name '*.beams' -exec cat {} + | wc -l)"
}
export -f one

printf '%s\n' "$@" | xargs -d '\n' -P "$(nproc)" -I '{}' bash -c 'one "$1"' _ '{}' | sort | tee "$out/status.tsv"
