#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: compare.sh PIECES STATES OUT
#
# STATES holds one directory per engraved state, each with the dist/ftp of
# its build.  For each piece of PIECES, collects the A4 PDF and MIDI files
# of the head (head-a or head-b), of the before state of its update commit
# where STATES has one, and of mutopiaproject.org, then compares the MIDI
# files event by event (mididiff.py) and the PDF files by their glyphs and
# words (glyphs.py, glyphdiff.py): published against head and before
# against head.
set -o errexit -o nounset -o pipefail
here=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
pieces=$1 states=$2 out=$3
mkdir -p -- "$out"
declare -A before=(
  [HoretzkyF/horetzky56]=hor-before
  [MussorgskyM/pictures-at-an-exhibition]=pict-before
  [SchubertF/D328/Erlkoenig_alt]=erl-before
  [VerdiG/Traviata_13]=trav-before
)
while IFS= read -r piece; do
  name=${piece##*/}
  w=$out/files/$piece
  mkdir -p -- "$w/pubraw" "$w/pub" "$w/head" "$w/before"
  url=https://www.mutopiaproject.org/ftp/$piece
  for f in "$name-a4.pdf" "$name-a4-pdfs.zip" "$name.mid" "$name-mids.zip"; do
    curl --silent --fail --location --retry 3 --output "$w/pubraw/$f" "$url/$f" || rm -f -- "$w/pubraw/$f"
  done
  python3 -I "$here/collect.py" "$w/pubraw" "$w/pub"
  for s in head-a head-b; do
    [[ -d $states/$s/dist/ftp/$piece ]] && python3 -I "$here/collect.py" "$states/$s/dist/ftp/$piece" "$w/head"
  done
  b=${before[$piece]:-}
  if [[ -n $b && -d $states/$b/dist/ftp/$piece ]]; then
    python3 -I "$here/collect.py" "$states/$b/dist/ftp/$piece" "$w/before"
  fi
  for old in pub before; do
    d=$out/$old-head/$piece
    mkdir -p -- "$d"
    for f in "$w/head"/*; do
      base=${f##*/}
      [[ -f $w/$old/$base ]] || continue
      case $base in
        *.mid)
          if python3 -I "$here/mididiff.py" "$w/$old/$base" "$f" >"$d/$base.txt"; then r=same; else r=different; fi
          printf '%s\t%s\t%s\n' "$piece" "$base" "$r" >>"$out/$old-head/midi.tsv"
          ;;
        *.pdf)
          python3 -I "$here/glyphs.py" "$w/$old/$base" >"$d/$base.$old.tsv"
          python3 -I "$here/glyphs.py" "$f" >"$d/$base.head.tsv"
          python3 -I "$here/glyphdiff.py" "$d/$base.$old.tsv" "$d/$base.head.tsv" >"$d/$base.diff.txt"
          printf '%s\t%s\t%s differences\n' "$piece" "$base" "$(wc -l <"$d/$base.diff.txt")" >>"$out/$old-head/pdf.tsv"
          ;;
      esac
    done
    for f in "$w/$old"/*; do
      [[ -f $w/head/${f##*/} ]] || printf '%s\t%s\tonly %s\n' "$piece" "${f##*/}" "$old" >>"$out/$old-head/missing.tsv"
    done
    for f in "$w/head"/*; do
      [[ $old == before || -f $w/$old/${f##*/} ]] || printf '%s\t%s\tonly head\n' "$piece" "${f##*/}" >>"$out/$old-head/missing.tsv"
    done
  done
  mapfile -t sel < <(find "$w/head" "$w/pub" -name '*.pdf' | grep -E '/(horetzky56|Erlkoenig_alt|Traviata_13|Fantasia|Veni_Creator-1er_verset|Titelouze-Conditor_alme_siderum-1er_verset|HWV370-violin|oboe|bydlo|great-gate|two-jews)\.pdf$' || true)
  for f in "${sel[@]}"; do
    kind=$(basename -- "$(dirname -- "$f")")
    python3 -I "$here/pages.py" "$out/pages/$kind" "$f"
  done
done <"$pieces"
