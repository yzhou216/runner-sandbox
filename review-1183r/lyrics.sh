#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: lyrics.sh PIECE SHA OUT
#
# Dumps the music events, lyrics included, of each top-level .ly file of
# ftp/PIECE at SHA, after convert-ly as the build does it, one file of
# events per score under OUT.  A score that fails is recorded in
# OUT/failed.txt.
set -o errexit -o nounset -o pipefail -o xtrace
piece=$1 sha=$2 out=$3
here=$(cd "$(dirname "$0")" && pwd)
mkdir --parents "$out"
out=$(cd "$out" && pwd)
rm --recursive --force mpl
git init --quiet mpl
git -C mpl remote add origin https://github.com/MutopiaProject/MutopiaProject.git
git -C mpl fetch --quiet --depth 1 origin "$sha"
git -C mpl checkout --quiet --detach FETCH_HEAD
cd mpl
: >"$out/failed.txt"
nix develop ../mp --command bash -c '
  set -o errexit -o nounset -o pipefail -o xtrace
  dir=$(mktemp --directory)
  cp --recursive --dereference "ftp/$0" "$dir/p"
  find "$dir/p" \( -name "*.ly" -o -name "*.ily" \) -exec convert-ly --loglevel=WARN --edit {} \;
  for lys in "$dir"/p/*-lys; do
    for f in "$lys"/*.ly; do
      b=$(basename "$f" .ly)
      if grep --quiet --recursive --fixed-strings "\"$b.ly\"" "$dir/p"; then continue; fi
      (cd "$lys" && lilypond --loglevel=ERROR --define-default=no-print-pages \
        --define-default=include-settings="$2/dump-events.ily" \
        --output="$dir/o-$b" "$b.ly" >"$1/$b.events" 2>"$1/$b.err") ||
        printf "%s\n" "$b" >>"$1/failed.txt"
    done
  done
' "$piece" "$out" "$here"
wc -l "$out"/*.events
cat "$out/failed.txt"
