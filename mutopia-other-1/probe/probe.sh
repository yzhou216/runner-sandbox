#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: probe.sh LYS OUT
#
# Run with LilyPond 2.26.0 and its convert-ly on PATH.  LYS is the -lys
# directory of HandelGF/HWV361/hwv361 as master has it.  Converts a copy
# as the build converts it, reduces HWV361-violin.ly, on which LilyPond
# aborts in Page_breaking::line_divisions_rec, with reduce.py, and engraves
# the reduced input and each input c*.ly of this directory.  Writes the
# reduced input and the output of each run to OUT, and a summary to
# OUT/probe.txt.

set -o nounset -o pipefail

here=$(cd -- "$(dirname -- "$0")" && pwd)
lys=$(cd -- "$1" && pwd)
out=$(mkdir -p -- "$2" && cd -- "$2" && pwd)
: >"$out/probe.txt"

# run NAME DIR FILE: engraves DIR/FILE to OUT/NAME
run() {
  local name=$1 dir=$2 file=$3 status
  mkdir -p -- "$out/$name"
  (cd -- "$dir" && lilypond -dno-point-and-click \
    --output="$out/$name/${file%.ly}" "$file" </dev/null) >"$out/$name.log" 2>&1
  status=$?
  printf '== %s: %s, exit status %s\n' "$name" "$file" "$status" >>"$out/probe.txt"
  grep --extended-regexp 'Assertion|error:|Aborted' -- "$out/$name.log" | head -n 5 >>"$out/probe.txt"
}

lilypond --version | head -n 1 >>"$out/probe.txt"
rm -rf -- "$out/src"
cp -r -- "$lys" "$out/src"
for file in "$out/src"/*.ly; do
  convert-ly --loglevel=ERROR --edit -- "$file" </dev/null
done
rm -f -- "$out/src"/*.ly~
run original "$out/src" HWV361-violin.ly

python3 -I "$here/reduce.py" "$out/src/HWV361-violin.ly" line_divisions_rec \
  "$out/reduced.ly" 2700 >>"$out/probe.txt" 2>&1
if [[ -f $out/reduced.ly ]]; then
  printf -- '-- reduced.ly\n' >>"$out/probe.txt"
  cat -- "$out/reduced.ly" >>"$out/probe.txt"
  run reduced "$out" reduced.ly
fi

for f in "$here"/c*.ly; do
  [[ -f $f ]] || continue
  run "$(basename -- "$f" .ly)" "$here" "$(basename -- "$f")"
done

cat -- "$out/probe.txt"
