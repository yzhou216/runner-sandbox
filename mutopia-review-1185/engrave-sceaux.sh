#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: engrave-sceaux.sh PIECE MAIN OUT
#
# Engraves an edition of Nicolas Sceaux at ftp/PIECE, whose main file
# PIECE/NAME-lys/MAIN the build of the stack does not find, as its own
# Makefile does: lilypond on MAIN from NAME-lys.  Run it at the root of a
# checkout of MutopiaProject.  The files are converted with convert-ly in a
# scratch copy first, as build-aux/engrave-piece.sh converts them.  The
# messages go to OUT/logs/PIECE.log, the scores to OUT/pdf/PIECE/, and the
# MIDI files to OUT/midi/PIECE/NAME[-N].mid.

set -o errexit -o nounset -o pipefail

piece=$1 main=$2 out=$3
name=${piece##*/}
series=$(lilypond --version | sed -nE '1s/^GNU LilyPond ([0-9]+\.[0-9]+).*/\1/p')
work=$(mktemp -d)
log=$out/logs/$piece.log
mkdir -p -- "$(dirname -- "$log")" "$out/pdf/$piece" "$out/midi/$piece" "$work/out"
cp -r -- "ftp/$piece/$name-lys" "$work/"
dir=$work/$name-lys
bom=$'\xef\xbb\xbf'
version_re="^(${bom})?[[:space:]]*\\\\version[[:space:]]*\"([0-9]+(\\.[0-9]+)*)\""
version_of() {
  sed -nE "/${version_re}/{s/${version_re}.*/\\2/p;q}" "$1"
}
mapfile -t files < <(find "$dir" -type f \( -name '*.ly' -o -name '*.ily' -o -name '*.lyi' \) ! -name '.*' | sort)
lowest=$(for f in "${files[@]}"; do version_of "$f"; done | sort -uV | head -n 1)
: >"$log"
status=0
for f in "${files[@]}"; do
  version=$(version_of "$f")
  from=()
  if [[ -z $version ]]; then
    version=$lowest
    from=(--from="$lowest" --no-version)
  fi
  if [[ $version != "$series".* ]]; then
    convert-ly --loglevel=WARN --edit "${from[@]}" "$f" </dev/null 2>>"$log" || status=1
  fi
done
start=$SECONDS
(cd -- "$dir" && lilypond --loglevel=WARNING -dno-point-and-click -I "$dir" \
  --output="$work/out/$name" "$main" </dev/null) 2>>"$log" || status=1
printf '%s: lilypond took %s s, status %s\n' "$piece" "$((SECONDS - start))" "$status" | tee --append "$log"
for f in "$work/out"/*.midi; do
  [[ -e $f ]] && cp -- "$f" "$out/midi/$piece/$(basename -- "${f%.midi}").mid"
done
find "$work/out" -maxdepth 1 -name '*.pdf' -exec cp -- {} "$out/pdf/$piece/" \;
rm -rf -- "$work"
exit "$status"
