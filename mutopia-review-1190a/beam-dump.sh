#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: beam-dump.sh MUTOPIA OUT PIECE...
#
# Engraves each score of each piece of the checkout MUTOPIA, as
# build-aux/piece-files.sh of that checkout finds them, with the lilypond
# on the PATH and beamdump-bars.ly, and writes its beams to
# OUT/beams/PIECE/ENTRY.beams and its messages to OUT/logs/PIECE/ENTRY.log.
# The pieces must declare the series of that lilypond.
set -o nounset -o pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
mutopia=$1 out=$2
shift 2
mkdir -p "$out/beams" "$out/logs"
work=$(mktemp -d)
export here mutopia out work

one() {
  # shellcheck source=/dev/null
  source "$mutopia/build-aux/piece-files.sh"
  local piece=$1 dir entry rel base status=ok
  dir=$mutopia/ftp/$piece
  mapfile -t entries < <(entries_of "$dir")
  for entry in "${entries[@]}"; do
    rel=${entry#"$dir"/}
    base=${entry##*/}
    mkdir -p "$out/beams/$piece/$(dirname "$rel")" "$out/logs/$piece/$(dirname "$rel")" "$work/out/$piece"
    if ! (cd "${entry%/*}" && timeout 1800 lilypond -dno-point-and-click \
      -dinclude-settings="$here/beamdump-bars.ly" \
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
