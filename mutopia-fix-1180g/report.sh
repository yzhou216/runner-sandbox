#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: report.sh LIST ROOT OUT
#
# Summarizes the build in ROOT (build/meta, build/logs, dist/ftp) of each
# piece of LIST into OUT:
#
#   status.txt    status and warning count of each piece, from its metadata
#   warnings.txt  each message of LilyPond and convert-ly, with the paper
#                 size and output of the run it comes from, as the lines
#                 "== lilypond ARGS" of a lilypond wrapper in the log tell
#   outputs.txt   files of dist/ftp/PIECE
#   x/            those files, with -pdfs.zip, -mids.zip, and -lys.zip
#                 unpacked into a directory of the same name
#   sums.txt      SHA-256 of each file under x/
#   pages.txt     pages of each PDF file under x/
#   notes.txt     note events of each MIDI file under x/ (notes.py), with
#                 the events themselves in notes/
#
# It needs python3, pdfinfo, and sha256sum.

set -o errexit -o nounset -o pipefail

if (($# != 3)); then
  printf 'Usage: report.sh LIST ROOT OUT\n' >&2
  exit 2
fi
list=$1
root=$2
out=$3
here=$(cd -- "$(dirname -- "$0")" && pwd)
mkdir -p -- "$out/x" "$out/notes"

while IFS= read -r piece; do
  [[ -n $piece ]] || continue
  meta=$root/build/meta/$piece.scm
  if [[ -f $meta ]]; then
    printf '%s %s warnings=%s\n' \
      "$(sed --quiet 's/^ (status \. \([a-z]*\))$/\1/p' "$meta")" "$piece" \
      "$(sed --quiet 's/^ (warnings \. \([0-9]*\))$/\1/p' "$meta")"
  else
    printf 'missing %s\n' "$piece"
  fi
done <"$list" >"$out/status.txt"

while IFS= read -r piece; do
  [[ -n $piece ]] || continue
  log=$root/build/logs/$piece.log
  [[ -f $log ]] || continue
  awk -v piece="$piece" '
    /^== lilypond / { paper = ""; output = ""; inrun = 1 }
    inrun && match($0, /paper-size=[a-z0-9]+/) { paper = substr($0, RSTART + 11, RLENGTH - 11) }
    inrun && match($0, /--output=[^ ]*/) { output = substr($0, RSTART + 9, RLENGTH - 9); sub(/.*\//, "", output); inrun = 0; next }
    inrun { next }
    /warning|error|Error|Assertion|Not smart|programming|[Cc]onvert|Fontconfig|Unbound|abort/ { print piece ": " paper " " output ": " $0 }
  ' "$log"
done <"$list" | sed --regexp-extended 's|: /[^:]*/([^/:]+:[0-9]+:)|: \1|' >"$out/warnings.txt"

: >"$out/outputs.txt"
while IFS= read -r piece; do
  [[ -n $piece ]] || continue
  dir=$root/dist/ftp/$piece
  [[ -d $dir ]] || continue
  find "$dir" -maxdepth 1 -type f -printf "$piece/%f\n" | LC_ALL=C sort >>"$out/outputs.txt"
  mkdir -p -- "$out/x/$piece"
  while IFS= read -r file; do
    base=${file##*/}
    case $base in
      *-pdfs.zip | *-mids.zip | *-lys.zip)
        python3 -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' \
          "$file" "$out/x/$piece/$base"
        ;;
      *) cp -- "$file" "$out/x/$piece/$base" ;;
    esac
  done < <(find "$dir" -maxdepth 1 -type f | LC_ALL=C sort)
done <"$list"

(cd -- "$out/x" && find . -type f -printf '%P\0' | LC_ALL=C sort --zero-terminated |
  xargs --null --no-run-if-empty sha256sum --) >"$out/sums.txt"

(cd -- "$out/x" && find . -type f -name '*.pdf' -printf '%P\n' | LC_ALL=C sort) |
  while IFS= read -r pdf; do
    printf '%s %s\n' "$(pdfinfo "$out/x/$pdf" | sed --quiet 's/^Pages: *//p')" "$pdf"
  done >"$out/pages.txt"

(cd -- "$out/x" && find . -type f -name '*.mid' -printf '%P\n' | LC_ALL=C sort) |
  while IFS= read -r midi; do
    dump=$out/notes/$midi.txt
    mkdir -p -- "$(dirname -- "$dump")"
    printf '%s %s\n' "$midi" "$(python3 -I "$here/notes.py" "$out/x/$midi" "$dump")"
  done >"$out/notes.txt"
