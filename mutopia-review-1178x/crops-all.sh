#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: crops-all.sh STATES.json PDFS REPORTS OUT
#
# Draws the contact sheets of OUT/rows: the contacts of each head state,
# those only in a state from its own PDFs, and those only in its parent
# from the PDFs of the parent, the last two only where the parent
# engraved.
set -o errexit -o nounset -o pipefail
here=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
states=$1 pdfs=$2 reports=$3 out=$4
mkdir -p -- "$out/sheets"
jq --raw-output '.[] | [.state, .piece, (.parent | if . == "" then "-" else . end)] | join(" ")' "$states" |
  while read -r state piece parent; do
    for kind in head added removed; do
      rows=$out/rows/$state.$kind.tsv
      [[ -f $rows && $(wc -l <"$rows") -gt 1 ]] || continue
      if [[ $kind != head ]]; then
        [[ -f $reports/$parent/status.txt && $(cat "$reports/$parent/status.txt") == ok ]] || continue
      fi
      src=$state
      [[ $kind == removed ]] && src=$parent
      dir=$pdfs/$src/dist/ftp/$piece
      [[ -d $dir ]] || continue
      python3 -I "$here/crops.py" "$dir" "$rows" "$out/sheets/$state.$kind"
    done
  done
