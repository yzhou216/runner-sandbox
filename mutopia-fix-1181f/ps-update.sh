#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Usage: ps-update.sh DIR
# Updates the four score files of PS-chopin-25-02 in DIR (a copy of
# PS-chopin-25-02-lys in the old syntax) to LilyPond 2.26 in place:
# convert-ly, the hand edits of ps-edits.py, and ly reformat as nix fmt runs it.
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
CL=/nix/store/90pqp6y52ma21z20mz727377drazd814-lilypond-2.26.0/bin/convert-ly
dir=$1
files=("$dir"/a4-chopin-25-02-wfp.ly "$dir"/a4-PS-chopin-25-02-i.ly "$dir"/letter-chopin-25-02-wfp.ly "$dir"/letter-PS-chopin-25-02-i.ly)
for f in "${files[@]}"; do
  "$CL" --edit --to=2.26.0 "$f" 2>>"${LOG:-/dev/null}"
  rm -f "$f~"
done
/nix/store/phzh0ymkfypfmmcgcdmj6rhd73iypiax-python3-3.14.10/bin/python3 -I "$here/${EDITS:-ps-edits.py}" "${files[@]}"
