#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Measure the engravings of the states named in STATES, from
# art/engrave-STATE/evidence.tar of an earlier run: ink contacts, with the
# contacts that involve a mark or curve listed and cropped, and staves.
# Errors of single pages are recorded in the reports.  PY is a Python with
# pymupdf, fontTools, and shapely.
set -uo pipefail
T=$(dirname "$(realpath "$0")")/tools
mkdir -p x pdf report crops
for st in $STATES; do
  tarball=art/engrave-$st/evidence.tar
  mkdir -p "x/$st"
  tar --extract --file="$tarball" --directory="x/$st"
  while IFS= read -r f; do
    rel=${f#"x/$st/dist/ftp/"}
    piece=$(dirname "$rel")
    case $f in
      *-a4-pdfs.zip) mkdir -p "pdf/$st/$piece/a4" && unzip -q -o -j "$f" -d "pdf/$st/$piece/a4" ;;
      *-let-pdfs.zip) mkdir -p "pdf/$st/$piece/let" && unzip -q -o -j "$f" -d "pdf/$st/$piece/let" ;;
      *-a4.pdf) mkdir -p "pdf/$st/$piece/a4" && cp -- "$f" "pdf/$st/$piece/a4/" ;;
      *-let.pdf) mkdir -p "pdf/$st/$piece/let" && cp -- "$f" "pdf/$st/$piece/let/" ;;
    esac
  done < <(find "x/$st/dist/ftp" -type f)
  mapfile -t pdfs < <(find "pdf/$st" -name '*.pdf' | sort)
  printf '%s: %s PDFs\n' "$st" "${#pdfs[@]}"
  "$PY" -I "$T/scan.py" contacts "report/contacts-$st.jsonl" "${pdfs[@]}" 2>"report/contacts-$st.err"
  "$PY" -I "$T/triage.py" "report/contacts-$st.jsonl" >"report/triage-$st.txt"
  "$PY" -I "$T/scan.py" staves "report/staves-$st.txt" "${pdfs[@]}" 2>"report/staves-$st.err"
  "$PY" -I "$T/crops.py" "report/contacts-$st.jsonl" "crops/$st" 1500 >/dev/null
  grep --count '^ERROR' "report/contacts-$st.jsonl" "report/staves-$st.txt"
  gzip -9 "report/contacts-$st.jsonl"
done
du -sh report crops
