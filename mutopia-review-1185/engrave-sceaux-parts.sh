#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: engrave-sceaux-parts.sh PIECE PARTS OUT
#
# Engraves the parts of an edition of Nicolas Sceaux at ftp/PIECE that
# PARTS lists, one per line as PIECE FILE NAME OPTIONS..., the scores
# files of MutopiaProject#1183 without their main.ly line and without
# -dinclude-settings, whose header file the build writes.  The files are
# converted with convert-ly in a scratch copy first, as
# engrave-sceaux.sh does, and each part is engraved with lilypond from
# NAME-lys.  The messages go to OUT/logs/PIECE.log and the scores to
# OUT/pdf/PIECE/.

set -o errexit -o nounset -o pipefail

piece=$1 parts=$2 out=$3
name=${piece##*/}
series=$(lilypond --version | sed -nE '1s/^GNU LilyPond ([0-9]+\.[0-9]+).*/\1/p')
work=$(mktemp -d)
log=$out/logs/$piece.log
mkdir -p -- "$(dirname -- "$log")" "$work/out"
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
while read -r part_piece file output options; do
  [[ $part_piece == "$piece" ]] || continue
  read -r -a option_list <<<"$options"
  start=$SECONDS
  part_status=0
  printf '### %s %s %s\n' "$file" "$output" "$options" >>"$log"
  (cd -- "$dir" && lilypond --loglevel=WARNING -dno-point-and-click "${option_list[@]}" \
    -I "$dir" --output="$work/out/$output" "$file" </dev/null) 2>>"$log" || part_status=1
  [[ $part_status == 0 ]] || status=1
  printf '%s %s: lilypond took %s s, status %s\n' "$piece" "$output" "$((SECONDS - start))" "$part_status" |
    tee --append "$log"
done <"$parts"
mkdir -p -- "$out/pdf/$piece"
find "$work/out" -maxdepth 1 -name '*.pdf' -exec cp -- {} "$out/pdf/$piece/" \;
rm -rf -- "$work"
exit "$status"
