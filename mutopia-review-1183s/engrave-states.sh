#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: engrave-states.sh SESSION OUT PIECE STATESFILE
#
# Run in the dev shell at the root of a clone of the project.  For each
# line "LABEL SHA CMD" of STATESFILE, where CMD is a base64-encoded Bash
# snippet or "-", checks out SHA, runs CMD at the root to make a variant,
# engraves PIECE with the build of the state and point-and-click turned
# on, and measures it into OUT/LABEL (measure.py, links.py, annot.py), with
# the PDFs and MIDI files in OUT/LABEL/dist.tar.
set -o nounset -o pipefail
session=$1 out=$2 piece=$3 states=$4
py() {
  nix shell --impure --expr "$PYENV" --command python3 -I "$@"
}
while read -r label sha cmd; do
  [[ -n $label ]] || continue
  rep=$out/$label
  mkdir -p -- "$rep"
  git checkout --quiet --force "$sha"
  git clean --quiet --force -d -x -e .direnv
  if [[ $cmd != - ]]; then
    printf '%s' "$cmd" | base64 --decode >"$rep/variant.sh"
    bash -x "$rep/variant.sh" >"$rep/variant.log" 2>&1 || echo "variant failed $label"
  fi
  git diff >"$rep/variant.diff"
  git status --short >>"$rep/variant.diff"
  sed --in-place 's/ --define-default=no-point-and-click//' build-aux/engrave-piece.sh
  {
    printf 'state %s %s\n' "$label" "$sha"
    make --keep-going --jobs="$(nproc)" PIECES_UNDER="$piece" pieces 2>&1 | tail -n 30
  } >"$rep/make.txt" 2>&1
  git checkout --quiet -- build-aux/engrave-piece.sh
  meta=build/meta/$piece.scm
  if [[ -f $meta ]]; then
    sed --quiet 's/^ (status \. \([a-z]*\))$/\1/p' "$meta" >"$rep/status.txt"
    cp -- "$meta" "$rep/meta.scm"
  else
    echo missing >"$rep/status.txt"
  fi
  cp -- "build/logs/$piece.log" "$rep/piece.log" 2>/dev/null || true
  printf '%s %s\n' "$label" "$(cat "$rep/status.txt")"
  if [[ -d dist/ftp/$piece ]]; then
    ls -lR "dist/ftp/$piece" >"$rep/dist-list.txt"
    py "$session/measure.py" "dist/ftp/$piece" "$rep" &&
      py "$session/links.py" "dist/ftp/$piece" "$rep/links.tsv" &&
      py "$session/annot.py" "$rep" "dist/ftp/$piece" || echo "measure failed $label"
    gzip --best --force -- "$rep/links.tsv"
    tar --create --file="$rep/dist.tar" --directory=dist/ftp "$piece"
  fi
  rm --recursive --force -- build dist
done <"$states"
