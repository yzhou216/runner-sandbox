#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: scan.sh REPO LYSDIR OUT VARIANT FILE...
# Applies VARIANT to REPO, engraves each FILE of LYSDIR (relative to the
# repository) on A4 and letter with the Cairo SVG backend and scan.ily, as
# build-aux/engrave-piece.sh runs LilyPond, and scans each engraving into
# OUT/VARIANT/FILE-PAPER.
set -o errexit -o nounset -o pipefail
repo=$1 lys=$2 out=$3 variant=$4
shift 4
here=$(cd "$(dirname "$0")" && pwd)
mkdir --parents "$out"
out=$(cd "$out" && pwd)
git -C "$repo" reset --quiet --hard HEAD
git -C "$repo" clean --quiet --force -d -x -- ftp
python3 "$here/variant.py" "$variant" "$repo" >"$out.variant.txt" 2>&1 || { cat "$out.variant.txt"; exit 1; }
lily=$(cd "$repo" && nix develop --command bash -c 'command -v lilypond')
loc=
[[ $variant != *C ]] || loc=C
for file in "$@"; do
  for paper in a4 letter; do
    o=$out/$variant/${file%.ly}-$paper
    mkdir --parents "$o/svg"
    cp "$out.variant.txt" "$o/variant.txt"
    start=$(date +%s)
    (cd "$repo/$lys" && env ${loc:+LC_ALL=$loc} SCAN_TABLE="$o/table.tsv" SOURCE_DATE_EPOCH=315532800 \
      "$lily" --loglevel=WARNING --define-default=no-point-and-click \
      --define-default=paper-size="$paper" \
      --define-default=include-settings="$here/scan.ily" \
      --define-default=backend=cairo --svg --output="$o/svg/out" "$file" </dev/null) >"$o/lily.log" 2>&1 ||
      echo "lilypond failed: $?" >>"$o/lily.log"
    echo "seconds $(($(date +%s) - start))" >>"$o/lily.log"
    ls "$o/svg" | head -3 >"$o/svg-names.txt"
    ls "$o/svg" | wc --lines >>"$o/svg-names.txt"
    /tmp/venv/bin/python "$here/scan_svg.py" "$o/svg" "$o/table.tsv" "$o" >"$o/scan.txt" 2>&1 || echo "scan failed: $?" >>"$o/scan.txt"
    rm --recursive --force "${o:?}/svg"
    gzip --force "$o/table.tsv" "$o/contacts.tsv" 2>/dev/null || true
  done
done
git -C "$repo" reset --quiet --hard HEAD
