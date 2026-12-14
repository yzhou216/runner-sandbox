#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: probe.sh FTP OUT
#
# Run with LilyPond 2.26.0 and its convert-ly on PATH.  FTP is the ftp
# directory of the pieces of the session.  Engraves, each in a scratch
# copy converted as the build converts it:
#
#   - the minimal inputs m*.ly of this directory,
#   - HandelGF/HWV361/hwv361 with the edits of each directory of hwv361/,
#     sed scripts named after the file they edit,
#   - AdamA/minuit_chretiens with the edits of each sed script of minuit/,
#   - bach-bwv1041-midi.ly of BachJS/BWV1041/bach-bwv1041-part-violin-solo,
#     which the build does not engrave, to compare its MIDI with the
#     published one.
#
# Writes the output of each run and its files to OUT, and a summary to
# OUT/probe.txt.

set -o nounset -o pipefail

here=$(cd -- "$(dirname -- "$0")" && pwd)
ftp=$(cd -- "$1" && pwd)
out=$(mkdir -p -- "$2" && cd -- "$2" && pwd)
: >"$out/probe.txt"

# Converts every .ly and .ily file of a directory from its version, or from
# the lowest version of the directory for a file that declares none
convert_dir() {
  local dir=$1 lowest file
  lowest=$(grep --recursive --no-filename --only-matching --perl-regexp \
    '\\version\s*"\K[0-9.]+' --include='*.ly' --include='*.ily' -- "$dir" | sort --version-sort | head -n 1)
  find "$dir" -type f \( -name '*.ly' -o -name '*.ily' \) -print0 |
    while IFS= read -r -d '' file; do
      if grep --quiet '\\version' -- "$file"; then
        convert-ly --loglevel=ERROR --edit -- "$file" </dev/null
      else
        convert-ly --loglevel=ERROR --edit --from="$lowest" --no-version -- "$file" </dev/null
      fi
    done
  find "$dir" -name '*~' -delete
}

# run NAME DIR FILE: engraves DIR/FILE to OUT/NAME
run() {
  local name=$1 dir=$2 file=$3 status
  mkdir -p -- "$out/$name"
  (cd -- "$dir" && lilypond --loglevel=WARNING -dno-point-and-click \
    --output="$out/$name/${file%.ly}" "$file" </dev/null) >"$out/$name.log" 2>&1
  status=$?
  printf '== %s: %s, exit status %s\n' "$name" "$file" "$status" >>"$out/probe.txt"
  grep --extended-regexp 'Assertion|error:|Aborted' -- "$out/$name.log" | head -n 5 >>"$out/probe.txt"
}

# copy NAME PIECE EDITS...: scratch copy of the -lys directory or the
# directory of PIECE in OUT/src/NAME, edited with the sed scripts EDITS
# and converted, printed
copy() {
  local name=$1 piece=$2 dir=$out/src/$1 lys edit
  shift 2
  lys=$ftp/$piece/${piece##*/}-lys
  [[ -d $lys ]] || lys=$ftp/$piece
  rm -rf -- "$dir"
  mkdir -p -- "$out/src"
  cp -r -- "$lys" "$dir"
  for edit in "$@"; do
    sed --in-place --file="$edit" -- "$dir/$(basename -- "$edit" .sed)"
  done
  convert_dir "$dir"
  printf '%s\n' "$dir"
}

for f in "$here"/m*.ly; do
  run "$(basename -- "$f" .ly)" "$here" "$(basename -- "$f")"
done

for v in "$here"/hwv361/*/; do
  v=$(basename -- "$v")
  shopt -s nullglob
  edits=("$here/hwv361/$v"/*.sed)
  shopt -u nullglob
  dir=$(copy "hwv361-$v" HandelGF/HWV361/hwv361 "${edits[@]}")
  run "hwv361-$v-score" "$dir" HWV361-score.ly
  run "hwv361-$v-violin" "$dir" HWV361-violin.ly
done

for edit in "$here"/minuit/*.sed; do
  v=$(basename -- "$edit" .sed)
  mkdir -p -- "$out/edits"
  cp -- "$edit" "$out/edits/minuit_chretiens.ly.sed"
  dir=$(copy "minuit-$v" AdamA/minuit_chretiens "$out/edits/minuit_chretiens.ly.sed")
  run "minuit-$v" "$dir" minuit_chretiens.ly
done

piece=BachJS/BWV1041/bach-bwv1041-part-violin-solo
dir=$(copy bwv1041-midi "$piece")
run bwv1041-midi "$dir" bach-bwv1041-midi.ly
mkdir -p -- "$out/bwv1041-published"
curl --silent --fail --location --output "$out/bwv1041-published.zip" \
  "https://www.mutopiaproject.org/ftp/$piece/${piece##*/}-mids.zip" &&
  python3 -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' \
    "$out/bwv1041-published.zip" "$out/bwv1041-published"
for f in "$out/bwv1041-published"/*.mid; do
  name=$(basename -- "$f")
  new=$(find "$out/bwv1041-midi" -name "$name" | head -n 1)
  printf '== bwv1041 %s: ' "$name" >>"$out/probe.txt"
  if [[ -z $new ]]; then
    printf 'not engraved\n' >>"$out/probe.txt"
  elif python3 -I "$here/../midi-notes.py" "$f" "$new" >"$out/bwv1041-$name.txt"; then
    printf 'same notes\n' >>"$out/probe.txt"
  else
    printf 'different notes\n' >>"$out/probe.txt"
    cat -- "$out/bwv1041-$name.txt" >>"$out/probe.txt"
  fi
done
ls -- "$out/bwv1041-midi" >>"$out/probe.txt"

cat -- "$out/probe.txt"
