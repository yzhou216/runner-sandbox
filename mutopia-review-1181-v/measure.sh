#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Measure the variants of mutopia-review-1181-v/states.txt against vhead:
# statuses and warnings, contacts that are not normal, marks of the i files
# of PS-chopin-25-02, crops, and MIDI notes.  PY is a Python with pymupdf,
# fontTools, and shapely.
set -uo pipefail
T=$(dirname "$(realpath "$0")")/tools
mkdir -p x pdf report crops
for tarball in art/engrave-*/evidence.tar; do
  st=$(basename "$(dirname "$tarball")")
  st=${st#engrave-}
  mkdir -p "x/$st"
  tar --extract --file="$tarball" --directory="x/$st"
  {
    printf '#### %s\n' "$st"
    cat "x/$st/logs/state.txt" "x/$st/logs/status.txt" "x/$st/logs/warnings.txt" 2>/dev/null
  } >>report/status.txt
  while IFS= read -r f; do
    rel=${f#"x/$st/dist/ftp/"}
    piece=$(dirname "$rel")
    case $f in
      *-a4-pdfs.zip) mkdir -p "pdf/$st/$piece/a4" && unzip -q -o -j "$f" -d "pdf/$st/$piece/a4" ;;
      *-let-pdfs.zip) mkdir -p "pdf/$st/$piece/let" && unzip -q -o -j "$f" -d "pdf/$st/$piece/let" ;;
      *-mids.zip) mkdir -p "pdf/$st/$piece/mid" && unzip -q -o -j "$f" -d "pdf/$st/$piece/mid" ;;
      *-a4.pdf) mkdir -p "pdf/$st/$piece/a4" && cp -- "$f" "pdf/$st/$piece/a4/" ;;
      *-let.pdf) mkdir -p "pdf/$st/$piece/let" && cp -- "$f" "pdf/$st/$piece/let/" ;;
      *.mid) mkdir -p "pdf/$st/$piece/mid" && cp -- "$f" "pdf/$st/$piece/mid/" ;;
    esac
  done < <(find "x/$st/dist/ftp" -type f 2>/dev/null)
  mapfile -t pdfs < <(find "pdf/$st" -name '*.pdf' | sort)
  ((${#pdfs[@]})) || continue
  "$PY" -I "$T/scan.py" contacts "report/contacts-$st.jsonl" "${pdfs[@]}"
  gzip -9 "report/contacts-$st.jsonl"
  "$PY" -I "$T/susp.py" "report/contacts-$st.jsonl.gz" v >"report/susp-$st.txt"
  mapfile -t ipdfs < <(find "pdf/$st/ChopinFF/O25" -path '*/a4/*-i.pdf' 2>/dev/null | sort)
  if ((${#ipdfs[@]})); then
    "$PY" -I "$T/scan.py" marks "report/marks-$st.jsonl" "${ipdfs[@]}"
    gzip -9 "report/marks-$st.jsonl"
  fi
done
(cd pdf && find . -type f -exec md5sum {} + | sort -k2) >report/md5.txt

# Crops of the contacts that are not normal, at most 120 for each state
for d in pdf/*/; do
  st=$(basename "$d")
  "$PY" -I - "report/contacts-$st.jsonl.gz" "report/sel-$st.jsonl" <<'PYEOF'
import gzip, json, sys
STRUCT = {'HEAD', 'STEM', 'BEAM', 'HBOX', 'LINE', 'STAFF', 'FLAG', 'LEDGER', 'BAR', 'VBOX'}
with open(sys.argv[2], 'w') as out:
    for line in gzip.open(sys.argv[1], 'rt'):
        if not line.startswith('{'):
            continue
        c = json.loads(line)
        k = {c['a']['k'], c['b']['k']}
        if k <= STRUCT or 'BRACE' in k or k in ({'TEXT'}, {'CLEF', 'TEXT'}) or '/let/' in c['pdf']:
            continue
        if k & {'DYN', 'SCRIPT', 'ACC', 'REST', 'DOT', 'MGLYPH', 'ARP'} or k == {'CURVE'} or k == {'LINE', 'TEXT'}:
            out.write(line)
PYEOF
  "$PY" -I "$T/crops.py" "report/sel-$st.jsonl" "crops/$st" 120 >/dev/null
done

# MIDI notes of each variant against vhead
for d in pdf/*/; do
  st=$(basename "$d")
  [[ $st == vhead ]] && continue
  for m in $(cd "pdf/$st" && find . -name '*.mid'); do
    printf '%s %s: %s\n' "$st" "$m" "$("$PY" -I "$T/midinotes.py" cmp "pdf/vhead/$m" "pdf/$st/$m" | tr '\n' ' ')"
  done
done >report/midi.txt 2>&1
du -sh report crops
