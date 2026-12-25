#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: run.sh ID PIECE
# Engraves the piece ftp/PIECE of the checkout mp/ as the build does, with
# build-aux/engrave-piece.sh (convert-ly included), then engraves the
# compiled copy again with rv-color.ily to PostScript, A4 and letter, and
# measures the ink of each score.
set -o errexit -o nounset -o pipefail -o xtrace
id=$1 piece=$2
root=$PWD
here=$root/review-1183m
out=$root/out/$id
mkdir -p "$out"/plain/a4 "$out"/plain/letter "$out"/color/a4 "$out"/color/letter "$out"/logs "$out"/tmp
name=${piece##*/}
export LILYPOND_VERSION=2.26.0
mkdir -p "$HOME/.cache/fontconfig"
printf '\\version "2.26.0"\n\\markup { a \\italic b \\bold c }\n' >"$out/warm.ly"
(cd "$out" && lilypond --loglevel=ERROR --output="$out/warm" warm.ly) || true

(cd mp && build-aux/engrave-piece.sh "ftp/$piece" "$out/pub" "$out/meta.scm" "$out/logs/build.log" "$out/lydir") \
  >"$out/logs/engrave.out" 2>&1 || echo "engrave status $?" >>"$out/logs/engrave.out"
cat "$out/logs/engrave.out"
cat "$out/meta.scm" || true
if [[ ! -d $out/lydir ]]; then
  echo "piece failed"
  exit 0
fi
ls -la "$out/pub"
# Published PDFs and MIDI
for f in "$out"/pub/*; do
  case $f in
  *-a4-pdfs.zip) unzip -q -o "$f" -d "$out/plain/a4" ;;
  *-let-pdfs.zip) unzip -q -o "$f" -d "$out/plain/letter" ;;
  *-mids.zip) mkdir -p "$out/mid" && unzip -q -o "$f" -d "$out/mid" ;;
  *-a4.pdf) cp "$f" "$out/plain/a4/$name.pdf" ;;
  *-let.pdf) cp "$f" "$out/plain/letter/$name.pdf" ;;
  *.mid) mkdir -p "$out/mid" && cp "$f" "$out/mid/" ;;
  esac
done
(cd "$out" && find plain mid -type f \( -name '*.pdf' -o -name '*.mid' \) -print0 2>/dev/null |
  LC_ALL=C sort --zero-terminated | xargs --null md5sum) >"$out/md5.txt" || true
python3 -I "$here/midi.py" "$out/midi.json" $(find "$out/mid" -name '*.mid' 2>/dev/null | LC_ALL=C sort) || true
for f in $(find "$out/plain" -name '*.pdf' | LC_ALL=C sort); do
  printf '%s %s\n' "${f#"$out"/plain/}" "$(python3 -I -c 'import fitz,sys; d=fitz.open(sys.argv[1]); print(len(d), round(d[0].rect.width,1), round(d[0].rect.height,1))' "$f")"
done >"$out/pages.txt"
cat "$out/pages.txt"

# Colored engraving of the compiled copy
source mp/build-aux/piece-files.sh
catalog=$root/mp/catalog
wrap=$out/rvwrap.ily
if sets_composer "$out/lydir"; then
  printf '\\include "%s"\n' "$here/rv-color.ily" >"$wrap"
else
  printf '\\include "composers.ily"\n\\include "%s"\n' "$here/rv-color.ily" >"$wrap"
fi
scores_of "$out/lydir" >"$out/scores.tsv"
cat "$out/scores.tsv"
: >"$out/jobs.txt"
while IFS=$'\t' read -r sdir file output key; do
  for paper in a4 letter; do
    printf '%s\t%s\t%s\t%s\n' "$sdir" "$file" "$output" "$paper" >>"$out/jobs.txt"
  done
done <"$out/scores.tsv"
color() {
  local sdir=$1 file=$2 output=$3 paper=$4
  local o=$out/color/$paper/$output
  mkdir -p "$(dirname "$o")" "$out/tmp/$paper-$output"
  (cd "$sdir" && SOURCE_DATE_EPOCH=315532800 TMPDIR=$out/tmp/$paper-$output RV_TABLE=$o.tsv \
    lilypond --loglevel=WARNING --define-default=no-point-and-click --define-default=paper-size="$paper" \
    --include="$catalog" --define-default=include-settings="$wrap" --ps --output="$o" "$file" </dev/null) \
    2>"$out/logs/color-$paper-$output.log" || echo "status $?" >>"$out/logs/color-$paper-$output.log"
  if [[ -s $o.ps ]]; then
    gs -q -dNOSAFER -dBATCH -dNOPAUSE -sDEVICE=pdfwrite -dNoOutputFonts -r7200 -o "$o.outlined.pdf" "$o.ps" \
      >"$out/logs/gs-$paper-$output.log" 2>&1 || echo "gs status $?" >>"$out/logs/gs-$paper-$output.log"
    rm -f "$o.ps"
    python3 -I "$here/scan.py" "$o.outlined.pdf" "$o.tsv" "$o.scan.json" 2>"$out/logs/scan-$paper-$output.log" ||
      echo "scan status $?" >>"$out/logs/scan-$paper-$output.log"
  fi
}
export -f color
export out catalog wrap here
tr '\t' '\n' <"$out/jobs.txt" | xargs --delimiter='\n' --max-procs=4 --max-args=4 bash -c 'color "$@"' _
rm -rf "$out/tmp"
