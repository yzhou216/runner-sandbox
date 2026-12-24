#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Measure the engravings in art/engrave-STATE/evidence.tar: statuses and
# warnings, ink contacts, staves and overhangs, distances of the marks of
# PS-chopin-25-02, object differences between states, and MIDI notes.
# PY is a Python with pymupdf, fontTools, and shapely.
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
done
(cd pdf && find . -type f -exec md5sum {} + | sort -k2) >report/md5.txt

# Contacts, staves and overhangs of every PDF of the head, and crops
mapfile -t headpdfs < <(find pdf/head -name '*.pdf' | sort)
"$PY" -I "$T/scan.py" contacts report/contacts-head.jsonl "${headpdfs[@]}"
"$PY" -I "$T/summarize.py" report/contacts-head.jsonl >report/contacts-head.txt
"$PY" -I "$T/scan.py" staves report/staves-head.txt "${headpdfs[@]}"
"$PY" -I "$T/crops.py" report/contacts-head.jsonl crops/head 2000 >/dev/null

# The other states: every PDF of the A4 run, and of the letter run where it
# differs from the A4 run
for d in pdf/*/; do
  st=$(basename "$d")
  [[ $st == head ]] && continue
  mapfile -t pdfs < <(find "pdf/$st" -path '*/a4/*.pdf' | sort)
  while IFS= read -r l; do
    a=${l/\/let\//\/a4\/}
    a=${a%-let.pdf}-a4.pdf
    [[ -f $a ]] && cmp -s "$a" "$l" && continue
    la=${l/\/let\//\/a4\/}
    [[ -f $la ]] && cmp -s "$la" "$l" && continue
    pdfs+=("$l")
  done < <(find "pdf/$st" -path '*/let/*.pdf' | sort)
  ((${#pdfs[@]})) || continue
  "$PY" -I "$T/scan.py" contacts "report/contacts-$st.jsonl" "${pdfs[@]}"
  "$PY" -I "$T/summarize.py" "report/contacts-$st.jsonl" >"report/contacts-$st.txt"
  "$PY" -I "$T/scan.py" staves "report/staves-$st.txt" "${pdfs[@]}"
done

# Marks of PS-chopin-25-02 and the two Chopin etudes in each state
for d in pdf/*/; do
  st=$(basename "$d")
  mapfile -t pdfs < <(find "pdf/$st/ChopinFF" -path '*/a4/*.pdf' 2>/dev/null | sort)
  ((${#pdfs[@]})) || continue
  "$PY" -I "$T/scan.py" marks "report/marks-$st.jsonl" "${pdfs[@]}"
  gzip -9 "report/marks-$st.jsonl"
done

# Differences between consecutive states of PS-chopin-25-02
ps=ChopinFF/O25/PS-chopin-25-02
pairs="S05:S06 S06:S07 S07:S08 S08:S09 S09:S10 S10:S11 S11:S12 S12:S13 S13:S14 S14:S15 S15:S16 S16:S17 S17:S18 S18:S19 S19:S20 S20:S21 S21:S22 S22:S23 S23:S24 S24:head S08:x9a S08:x9b S08:x9c S10:x11 S11:x11 S12:x13 S13:x13 S13:x14 S14:x14 S24:x25 S24:x26 head:x26"
for pr in $pairs; do
  a=${pr%:*} b=${pr#*:}
  for f in a4-chopin-25-02-wfp a4-PS-chopin-25-02-i letter-chopin-25-02-wfp letter-PS-chopin-25-02-i; do
    pa=pdf/$a/$ps/a4/$f.pdf pb=pdf/$b/$ps/a4/$f.pdf
    [[ -f $pa && -f $pb ]] || continue
    if cmp -s "$pa" "$pb"; then
      printf 'diff %s %s %s: identical\n' "$a" "$b" "$f"
    else
      "$PY" -I "$T/scan.py" diff "$pa" "$pb"
    fi
  done
done >report/diffs-ps.txt 2>&1

# MIDI notes between states
cmpmid() {
  local a=$1 b=$2 piece=$3
  for ma in "pdf/$a/$piece/mid/"*.mid; do
    [[ -f $ma ]] || continue
    mb=pdf/$b/$piece/mid/$(basename "$ma")
    if [[ -f $mb ]]; then
      printf '%s %s->%s %s: %s\n' "$piece" "$a" "$b" "$(basename "$ma")" "$("$PY" -I "$T/midinotes.py" cmp "$ma" "$mb" | tr '\n' ' ')"
    else
      printf '%s %s->%s %s: missing in %s\n' "$piece" "$a" "$b" "$(basename "$ma")" "$b"
    fi
  done
}
{
  prev=
  for st in S05 S06 S07 S08 S09 S10 S11 S12 S13 S14 S15 S16 S17 S18 S19 S20 S21 S22 S23 S24 head x9a x9b x9c x11 x13 x14 x25 x26; do
    [[ -n $prev ]] && cmpmid "$prev" "$st" "$ps"
    case $st in x*) ;; *) prev=$st ;; esac
  done
  for st in x9a x9b x9c x11 x13 x14 x25 x26; do cmpmid S24 "$st" "$ps"; done
  cmpmid op1009-27c head ChopinFF/O10/chopin-op-10-09-wfi
  cmpmid op1009-x5 op1009-27c ChopinFF/O10/chopin-op-10-09-wfi
  cmpmid op1002-x4 head ChopinFF/O10/10-02-i
  cmpmid mend-fda head Mendelssohn-BartholdyF/O23/Mendelssohn-BartholdyF_op_23_No_1
  cmpmid mend-fda head Mendelssohn-BartholdyF/O69/MWV60/Nunc-dimittis
  cmpmid base glad-c5a SousaJP/TheGladiator
  cmpmid glad-c5a head SousaJP/TheGladiator
  cmpmid base head SousaJP/TheInvincibleEagle
  cmpmid base head SousaJP/TheLibertyBell
  cmpmid bmh-x head EmmettDD/bmh
  cmpmid sor2-x head SorF/O2/sor_op2_2
  while IFS= read -r piece; do cmpmid base head "$piece"; done <"$(dirname "$T")/pieces.txt"
} >report/midi.txt 2>&1
du -sh report crops
