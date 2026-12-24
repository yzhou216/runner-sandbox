#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: crop.sh REPO OUT VARIANT LYSDIR FILE PAPER CROP...
# Applies VARIANT, engraves FILE of LYSDIR as build-aux/engrave-piece.sh
# does, and writes for each CROP, given as PAGE:X:Y in points from the top
# left corner, a 200 dpi PNG of the 160 by 100 point area around X and Y.
set -o errexit -o nounset -o pipefail
repo=$1 out=$2 variant=$3 lys=$4 file=$5 paper=$6
shift 6
here=$(cd "$(dirname "$0")" && pwd)
mkdir --parents "$out"
out=$(cd "$out" && pwd)
git -C "$repo" reset --quiet --hard HEAD
git -C "$repo" clean --quiet --force -d -x -- ftp
python3 "$here/variant.py" "$variant" "$repo"
lily=$(cd "$repo" && nix develop --command bash -c 'command -v lilypond')
name=$variant-${file%.ly}-$paper
(cd "$repo/$lys" && "$lily" --loglevel=WARNING --define-default=no-point-and-click \
  --define-default=paper-size="$paper" --output="$out/$name" "$file" </dev/null) >"$out/$name.log" 2>&1 || true
for c in "$@"; do
  IFS=: read -r page x y <<<"$c"
  px=$(( (${x%.*} - 80) * 200 / 72 )) py=$(( (${y%.*} - 50) * 200 / 72 ))
  (( px >= 0 )) || px=0
  (( py >= 0 )) || py=0
  pdftoppm -png -r 200 -f "$page" -l "$page" -x "$px" -y "$py" -W 444 -H 278 -singlefile \
    "$out/$name.pdf" "$out/$name-p$page-x${x%.*}-y${y%.*}"
done
rm --force "$out/$name.pdf"
git -C "$repo" reset --quiet --hard HEAD
