#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: local-fantasia.sh PROJECT COMMIT OUT
#
# Local build of MozartWA/KV594/Fantasia at COMMIT of the project checkout
# PROJECT with point-and-click links and the bar log, as for
# collisions/Fantasia-*.sites.txt: converts the files of the piece with
# convert-ly, as the build does, engraves them for A4 and letter with the
# LilyPond 2.26.0 of the devshell of PROJECT, scans the PDFs, and groups
# the hits into sites.  The scans of these PDFs are the same as those of
# the PDFs of the runs.  tools/barlog.ily includes composers.ily of the
# catalog, which Fantasia does not need, so the build uses a copy without
# that line.
set -o errexit -o nounset -o pipefail

project=$1 commit=$2 out=$3
here=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
[[ -n $project && -n $commit && -n $out ]] || exit 2
mkdir -p -- "$out"
out=$(realpath -- "$out")
git -C "$project" archive "$commit" ftp/MozartWA/KV594/Fantasia/Fantasia-lys |
  tar --extract --directory="$out" --strip-components=4
grep --invert-match 'include "composers.ily"' "$here/tools/barlog.ily" >"$out/barlog.ily"
# shellcheck disable=SC2016
(cd -- "$project" && OUT=$out nix develop --command bash -c '
  for f in "$OUT"/Fantasia-lys/*.ly; do convert-ly --loglevel=WARN --edit "$f" </dev/null; done
  for paper in a4 letter; do
    (cd "$OUT/Fantasia-lys" && lilypond --loglevel=WARNING -dpaper-size="$paper" \
      -dinclude-settings="$OUT/barlog.ily" --output="$OUT/Fantasia-$paper" Fantasia.ly \
      2>"$OUT/log-$paper.txt")
  done')
pyenv='(builtins.getFlake "nixpkgs").legacyPackages.x86_64-linux.python3.withPackages (p: [p.pymupdf p.numpy p.scipy p.fonttools])'
# shellcheck disable=SC2016
nix shell --impure --expr "$pyenv" --command bash -c '
  for paper in a4 letter; do
    python3 -I "$1/tools/scan.py" "$2/scan-$paper.tsv" "$2/Fantasia-$paper.pdf"
  done
  python3 -I "$1/tools/sites.py" \
    "fan:$2/scan-a4.tsv:$2/log-a4.txt:$2/Fantasia-lys" \
    "fan:$2/scan-letter.tsv:$2/log-letter.txt:$2/Fantasia-lys" >"$2/sites.txt"
' bash "$here" "$out"
