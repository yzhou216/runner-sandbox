#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: run.sh STATE TARGET [MODE]
# Engraves a state of MutopiaProject PR 1188 (mp/ with states/STATE.patch
# applied) on A4 and letter, as the build does (plain), and again with
# rv-color.ily to PostScript (color), then measures the colored output.
# TARGET is DS (David score), DP (David parts), or H (Hippolyte).  MODE
# "plain" skips the colored engraving.
set -o errexit -o nounset -o pipefail -o xtrace
state=$1 target=$2 mode=${3:-full}
root=$PWD
here=$root/review-1188d
case $target in
DS | DP)
  piece=CharpentierMA/H490/DavidEtJonathas
  dir=$root/mp/ftp/$piece/DavidEtJonathas-lys
  if [[ $target == DS ]]; then
    names=(DavidEtJonathas)
  else
    names=(DavidEtJonathas-basse-continue DavidEtJonathas-basse DavidEtJonathas-dessus1
      DavidEtJonathas-dessus2 DavidEtJonathas-haute-contre DavidEtJonathas-taille DavidEtJonathas-voix)
  fi
  ;;
T)
  piece=test
  dir=$here/test
  names=(test)
  ;;
H)
  piece=RameauJP/HippolyteEtAricie
  dir=$root/mp/ftp/$piece/HippolyteEtAricie-lys
  names=(HippolyteEtAricie)
  ;;
*) exit 2 ;;
esac
out=$root/out/$state-$target
mkdir -p "$out"/plain/a4 "$out"/plain/letter "$out"/color/a4 "$out"/color/letter "$out"/logs "$out"/tmp

jobs=$out/jobs.txt
: >"$jobs"
for name in "${names[@]}"; do
  for paper in a4 letter; do
    printf 'plain %s %s\n' "$name" "$paper" >>"$jobs"
    [[ $mode == plain ]] || printf 'color %s %s\n' "$name" "$paper" >>"$jobs"
  done
done

engrave() {
  local kind=$1 name=$2 paper=$3 seed
  seed=$(printf '%s %s %s\n' "$piece" "$name" "$paper" | cksum | cut --delimiter=' ' --fields=1)
  mkdir -p "$out/tmp/$kind-$paper-$name"
  if [[ $kind == plain ]]; then
    (cd "$dir" && SOURCE_DATE_EPOCH=1767225600 TMPDIR=$out/tmp/$kind-$paper-$name \
      lilypond --loglevel=WARNING --define-default=no-point-and-click \
      --define-default=random-seed="$seed" --define-default=paper-size="$paper" \
      --output="$out/plain/$paper/$name" "$name.ly" </dev/null) 2>"$out/logs/plain-$paper-$name.log" ||
      echo "status $?" >>"$out/logs/plain-$paper-$name.log"
  else
    (cd "$dir" && SOURCE_DATE_EPOCH=1767225600 TMPDIR=$out/tmp/$kind-$paper-$name \
      RV_TABLE=$out/color/$paper/$name.tsv \
      lilypond --loglevel=WARNING --define-default=no-point-and-click \
      --define-default=random-seed="$seed" --define-default=paper-size="$paper" \
      --define-default=include-settings="$here/rv-color.ily" --ps \
      --output="$out/color/$paper/$name" "$name.ly" </dev/null) 2>"$out/logs/color-$paper-$name.log" ||
      echo "status $?" >>"$out/logs/color-$paper-$name.log"
    if [[ -s $out/color/$paper/$name.ps ]]; then
      gs -q -dNOSAFER -dBATCH -dNOPAUSE -sDEVICE=pdfwrite -dNoOutputFonts -r72000 \
        -o "$out/color/$paper/$name.outlined.pdf" "$out/color/$paper/$name.ps" \
        >"$out/logs/gs-$paper-$name.log" 2>&1 || echo "gs status $?" >>"$out/logs/gs-$paper-$name.log"
      [[ $piece == test ]] || rm -f "$out/color/$paper/$name.ps"
      python3 -I "$here/scan.py" "$out/color/$paper/$name.outlined.pdf" "$out/color/$paper/$name.tsv" \
        "$out/color/$paper/$name.scan.json" 2>"$out/logs/scan-$paper-$name.log" ||
        echo "scan status $?" >>"$out/logs/scan-$paper-$name.log"
    fi
  fi
}
export -f engrave
export out dir piece here
# Fontconfig cache made once, before the parallel runs
mkdir -p "$HOME/.cache/fontconfig"
printf '\\version "2.26.0"\n\\markup { a \\italic b \\bold c }\n' >"$out/warm.ly"
(cd "$out" && lilypond --loglevel=ERROR --output="$out/warm" warm.ly) || true
xargs --arg-file="$jobs" --max-procs=4 --max-lines=1 bash -c 'engrave $0 $1 $2'

# Hashes of the plain output, MIDI notes, and warnings
(cd "$out/plain" && find . -type f \( -name '*.pdf' -o -name '*.midi' -o -name '*.mid' \) -print0 |
  LC_ALL=C sort --zero-terminated | xargs --null md5sum) >"$out/md5.txt"
python3 -I "$here/midi.py" "$out/midi-a4.json" $(find "$out/plain/a4" -name '*.midi' | LC_ALL=C sort)
python3 -I "$here/midi.py" "$out/midi-letter.json" $(find "$out/plain/letter" -name '*.midi' | LC_ALL=C sort)
for f in "$out"/plain/*/*.pdf; do
  printf '%s %s\n' "${f#"$out"/plain/}" "$(python3 -I -c 'import fitz,sys; d=fitz.open(sys.argv[1]); print(len(d), round(d[0].rect.width,1), round(d[0].rect.height,1))' "$f")"
done >"$out/pages.txt"
if [[ $piece == test ]]; then "$here/gstest.sh" "$out/color/a4/test.ps" >"$out/logs/gstest.log" 2>&1; fi
rm -rf "$out/tmp"
