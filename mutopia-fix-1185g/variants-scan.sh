#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: variants-scan.sh SESSION
#
# Scans the PDFs under pdf/PIECE of each piece and variant of
# SESSION/variants.txt into scans/, turning the pages first for the kind
# rot, and prints the contacts only in the piece (<) or only in the
# variant (>), with cdiff.py.  The name of a variant is replaced by that
# of its piece in the scans, so that the PDFs pair up.
set -o errexit -o nounset -o pipefail
session=$1
mkdir -p scans
scan() {
  local p=$1 kind=$2 from=$3 to=$4 n=${1//\//_} pdf pages
  if [[ $kind == rot ]]; then
    python3 -I "$session/rotscan.py" "$session/collide.py" "$session/gaps.py" "scans/$n.tsv" $(find "pdf/$p" -name '*.pdf' | sort)
  else
    : >"scans/$n.tsv"
    for pdf in $(find "pdf/$p" -name '*.pdf' | sort); do
      pages=$(python3 -I -c 'import sys, pymupdf; print(pymupdf.open(sys.argv[1]).page_count)' "$pdf")
      python3 -I "$session/scan.py" "scans/$n.part" "$pdf" "$pdf" 1 "$pages"
      cat "scans/$n.part" >>"scans/$n.tsv"
    done
    rm --force -- "scans/$n.part"
  fi
  [[ -z $from ]] || sed --in-place "s|$from|$to|g" "scans/$n.tsv"
  echo "scanned $p: $(wc --lines <"scans/$n.tsv") rows"
}
declare -A kinds=()
while read -r piece variant kind; do
  kinds[$piece]=$kind
  scan "$piece-$variant" "$kind" "${piece##*/}-$variant" "${piece##*/}" &
done <"$session/variants.txt"
for piece in "${!kinds[@]}"; do
  scan "$piece" "${kinds[$piece]}" "" "" &
done
for job in $(jobs -p); do wait "$job"; done
while read -r piece variant kind; do
  flag=()
  [[ $kind != rot ]] || flag=(--rotated)
  echo "== $piece-$variant against $piece"
  python3 -I "$session/cdiff.py" "${flag[@]}" "scans/${piece//\//_}.tsv" "scans/${piece//\//_}-$variant.tsv"
done <"$session/variants.txt"
