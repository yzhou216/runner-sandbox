#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: test.sh EDITION VARIANT OUT
#
# Copies the -lys directory of the Sceaux edition EDITION (messiah or
# phaeton) from the checkout of MutopiaProject in mutopia/, applies VARIANT
# with variant.py, converts the files with convert-ly as engrave-sceaux.sh
# of mutopia/2026-12-17-review-1185 does, and engraves each of two pieces
# alone, from a main file with only that piece.  The status of each
# engraving goes to OUT/status.txt, its messages to OUT/EDITION-VARIANT-
# PIECE.log, and its PDF to OUT/.

set -o errexit -o nounset -o pipefail

edition=$1 variant=$2 out=$(realpath -m -- "$3")
here=$(dirname -- "$(realpath -- "$0")")
case $edition in
messiah)
  piece=HandelGF/HWV56/Messiah
  pieces="CDairBass BLchorus"
  head='\include "Haendel/Oratorio/Messiah/common.ily"'
  ;;
phaeton)
  piece=LullyJB/LWV61/LWV61Phaeton
  pieces="CDAepaphusLibye AABtroupe"
  head='\include "italiano.ly"
#(set-global-staff-size 14)
\include "common/common.ily"
\setOpus "Lully/Opera/LWV61Phaeton"
\opusTitle "Phaeton"
\include "Lully/Opera/LWV61Phaeton/common.ily"'
  ;;
esac
name=${piece##*/}
work=$(mktemp -d)
mkdir -p -- "$out"
cp -r -- "mutopia/ftp/$piece/$name-lys" "$work/"
dir=$work/$name-lys
python3 -I "$here/variant.py" "$dir" "$variant" | tee "$out/$edition-$variant-variant.txt"
series=$(lilypond --version | sed -nE '1s/^GNU LilyPond ([0-9]+\.[0-9]+).*/\1/p')
bom=$'\xef\xbb\xbf'
version_re="^(${bom})?[[:space:]]*\\\\version[[:space:]]*\"([0-9]+(\\.[0-9]+)*)\""
version_of() {
  sed -nE "/${version_re}/{s/${version_re}.*/\\2/p;q}" "$1"
}
mapfile -t files < <(find "$dir" -type f \( -name '*.ly' -o -name '*.ily' -o -name '*.lyi' \) ! -name '.*' | sort)
lowest=$(for f in "${files[@]}"; do version_of "$f"; done | sort -uV | head -n 1)
for f in "${files[@]}"; do
  version=$(version_of "$f")
  from=()
  if [[ -z $version ]]; then
    version=$lowest
    from=(--from="$lowest" --no-version)
  fi
  if [[ $version != "$series".* ]]; then
    convert-ly --loglevel=WARN --edit "${from[@]}" "$f" </dev/null 2>>"$out/$edition-$variant-convert.log" || true
  fi
done
cp -- "$dir/common/staff.ily" "$out/$edition-$variant-staff.ily"
for p in $pieces; do
  main=$dir/test-$p.ly
  printf '\\version "2.26.0"\n%s\n\\bookpart {\n  \\pieceToc \\markup { %s }\n  \\includeScore "%s"\n}\n' \
    "$head" "$p" "$p" >"$main"
  status=0
  (cd -- "$dir" && timeout 1800 lilypond -dno-point-and-click -I "$dir" \
    --output="$out/$edition-$variant-$p" "$main" </dev/null) >"$out/$edition-$variant-$p.log" 2>&1 || status=$?
  printf '%s %s %s: status %s, %s programming errors, %s warnings\n' "$edition" "$variant" "$p" "$status" \
    "$(grep --count 'programming error' "$out/$edition-$variant-$p.log" || true)" \
    "$(grep --count 'warning' "$out/$edition-$variant-$p.log" || true)" | tee --append "$out/status.txt"
done
