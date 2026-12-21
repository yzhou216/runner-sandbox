#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: compare-builds.sh OLD NEW LIST OUT
#
# OLD and NEW are the roots of two builds of MutopiaProject, each with
# build/logs, build/meta, and dist/ftp.  For each piece of LIST, compares
# the warnings of LilyPond, the note events of each MIDI file with
# midi-events.py and midi-notes.py, and the pages of each PDF rendered
# at 50 dpi in gray with pdftoppm.  Writes OUT/compare.tsv (piece, kind,
# file, result), the warnings of each build to OUT/warnings/, the
# comparisons to OUT/midi/, and prints a summary.  Exits with status 1
# when a piece did not engrave in either build.

set -o errexit -o nounset -o pipefail

here=$(cd -- "$(dirname -- "$0")" && pwd)
old=$1 new=$2 list=$3 out=$4
mkdir -p -- "$out/warnings" "$out/midi" "$out/unpacked"
: >"$out/compare.tsv"
status=0

unpack() {
  python3 -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$1" "$2"
}

# Files of a kind of one build of a piece, unpacked into DIR
files_of() {
  local root=$1 piece=$2 dir=$3 name=${2##*/} f
  mkdir -p -- "$dir/midi" "$dir/a4" "$dir/let"
  for f in "$root/dist/ftp/$piece/$name".mid; do [[ -f $f ]] && cp -- "$f" "$dir/midi/"; done
  [[ -f $root/dist/ftp/$piece/$name-mids.zip ]] && unpack "$root/dist/ftp/$piece/$name-mids.zip" "$dir/midi"
  for size in a4 let; do
    [[ -f $root/dist/ftp/$piece/$name-$size.pdf ]] && cp -- "$root/dist/ftp/$piece/$name-$size.pdf" "$dir/$size/"
    [[ -f $root/dist/ftp/$piece/$name-$size-pdfs.zip ]] && unpack "$root/dist/ftp/$piece/$name-$size-pdfs.zip" "$dir/$size"
  done
  return 0
}

# Warnings of LilyPond in the log of a piece, with the scratch directory of
# the build and the line and column numbers taken out
warnings_of() {
  grep --ignore-case --extended-regexp 'warning|error' "$1" |
    grep --invert-match 'Fontconfig error' |
    sed -E 's#^/[^ ]*/ly/[^/]*/##; s#:[0-9]+(:[0-9]+)?: #: #' | sort || true
}

# Status of a piece in a build: ok or failed from its metadata, which
# build/meta/PIECE.scm holds since the tooling at e0407b29e and
# build/meta/PIECE.json before, or missing
status_of() {
  local meta=$1/build/meta/$2
  if [[ -f $meta.scm ]]; then
    grep --quiet --line-regexp ' (status . ok)' "$meta.scm" && printf ok || printf failed
  elif [[ -f $meta.json ]]; then
    jq --raw-output .status "$meta.json"
  else
    printf missing
  fi
}

record() {
  printf '%s\t%s\t%s\t%s\n' "$@" >>"$out/compare.tsv"
}

while IFS= read -r piece; do
  s_old=$(status_of "$old" "$piece")
  s_new=$(status_of "$new" "$piece")
  record "$piece" status - "old $s_old, new $s_new"
  if [[ $s_old != ok || $s_new != ok ]]; then
    status=1
    continue
  fi
  w=$out/warnings/$piece
  mkdir -p -- "$w"
  warnings_of "$old/build/logs/$piece.log" >"$w/old.txt"
  warnings_of "$new/build/logs/$piece.log" >"$w/new.txt"
  grep --ignore-case --extended-regexp 'warning|error' "$old/build/logs/$piece.log" >"$w/old-raw.txt" || true
  grep --ignore-case --extended-regexp 'warning|error' "$new/build/logs/$piece.log" >"$w/new-raw.txt" || true
  if diff -- "$w/old.txt" "$w/new.txt" >"$w/diff.txt"; then
    record "$piece" warnings - "same ($(wc -l <"$w/new.txt"))"
  else
    record "$piece" warnings - "different: $(grep -c '^<' "$w/diff.txt" || true) only old, $(grep -c '^>' "$w/diff.txt" || true) only new"
  fi
  u=$out/unpacked/$piece
  files_of "$old" "$piece" "$u/old"
  files_of "$new" "$piece" "$u/new"
  m=$out/midi/$piece
  mkdir -p -- "$m"
  while IFS= read -r file; do
    if [[ ! -f $u/old/midi/$file ]]; then
      result=only-new
    elif [[ ! -f $u/new/midi/$file ]]; then
      result=only-old
    elif python3 -I "$here/midi-events.py" "$u/old/midi/$file" "$u/new/midi/$file" >"$m/$file.events.txt"; then
      result=same-events
    elif python3 -I "$here/midi-notes.py" "$u/old/midi/$file" "$u/new/midi/$file" >"$m/$file.notes.txt"; then
      result=same-notes-other-events
    else
      result=different
    fi
    record "$piece" midi "$file" "$result"
  done < <({ ls -- "$u/old/midi"; ls -- "$u/new/midi"; } | sort -u)
  for size in a4 let; do
    while IFS= read -r file; do
      if [[ ! -f $u/old/$size/$file ]]; then
        result=only-new
      elif [[ ! -f $u/new/$size/$file ]]; then
        result=only-old
      else
        for side in old new; do
          mkdir -p -- "$u/$side/png-$size/${file%.pdf}"
          pdftoppm -r 50 -gray -png "$u/$side/$size/$file" "$u/$side/png-$size/${file%.pdf}/p"
        done
        n_old=$(find "$u/old/png-$size/${file%.pdf}" -name '*.png' | wc -l)
        n_new=$(find "$u/new/png-$size/${file%.pdf}" -name '*.png' | wc -l)
        if [[ $n_old != "$n_new" ]]; then
          result="different page count: $n_old old, $n_new new"
        else
          differ=$( (cd "$u/old/png-$size/${file%.pdf}" && md5sum -- *.png) |
            (cd "$u/new/png-$size/${file%.pdf}" && md5sum --check --quiet 2>/dev/null) | grep -c FAILED || true)
          if ((differ == 0)); then
            result="same pages ($n_new)"
          else
            result="$differ of $n_new pages differ"
          fi
        fi
      fi
      record "$piece" "pdf-$size" "$file" "$result"
    done < <({ ls -- "$u/old/$size"; ls -- "$u/new/$size"; } | grep '\.pdf$' | sort -u)
  done
done <"$list"

column --table --separator=$'\t' "$out/compare.tsv"
printf '\nMIDI files with the same note events: %s of %s\n' \
  "$(awk -F'\t' '$2 == "midi" && $4 == "same-events"' "$out/compare.tsv" | wc -l)" \
  "$(awk -F'\t' '$2 == "midi"' "$out/compare.tsv" | wc -l)"
printf 'PDF files with the same pages: %s of %s\n' \
  "$(awk -F'\t' '$2 ~ /^pdf/ && $4 ~ /^same pages/' "$out/compare.tsv" | wc -l)" \
  "$(awk -F'\t' '$2 ~ /^pdf/' "$out/compare.tsv" | wc -l)"
exit "$status"
