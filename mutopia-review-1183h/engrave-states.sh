#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: engrave-states.sh SESSION OUT STATESFILE
#
# Run in the dev shell at the root of a clone of the project.  For each
# line "LABEL SHA PIECE PATCH" of STATESFILE, checks out SHA, applies
# SESSION/patches/PATCH.diff unless PATCH is "-", engraves PIECE with the
# build of the state and point-and-click turned on, and measures it into
# OUT/LABEL (measure.py, links.py, annot.py), with the PDFs and MIDI in
# OUT/LABEL/dist.tar.
set -o nounset -o pipefail
session=$1 out=$2 states=$3
py() {
  nix shell --impure --expr "$PYENV" --command python3 -I "$@"
}
while read -r label sha piece patch; do
  [[ -n $label ]] || continue
  rep=$out/$label
  mkdir -p -- "$rep"
  git checkout --quiet --force "$sha"
  git clean --quiet --force -d -x -e .direnv
  if [[ $patch != - ]]; then
    git apply --verbose "$session/patches/$patch.diff" >"$rep/apply.txt" 2>&1 || echo "patch failed $label" | tee --append "$rep/apply.txt"
  fi
  git diff >"$rep/variant.diff"
  sed --in-place 's/ --define-default=no-point-and-click//' build-aux/engrave-piece.sh
  start=$(date +%s)
  {
    printf 'state %s %s %s %s\n' "$label" "$sha" "$piece" "$patch"
    make --keep-going --jobs="$(nproc)" PIECES_UNDER="$piece" pieces 2>&1 | tail -n 30
  } >"$rep/make.txt" 2>&1
  echo "engrave seconds $(($(date +%s) - start))" >>"$rep/make.txt"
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
    (cd "dist/ftp/$piece" && find . -type f -printf '%P %s\n' | LC_ALL=C sort) >"$rep/dist-files.txt"
    py "$session/measure.py" "dist/ftp/$piece" "$rep" &&
      py "$session/links.py" "dist/ftp/$piece" "$rep/links.tsv" &&
      py "$session/annot.py" "$rep" "dist/ftp/$piece" || echo "measure failed $label"
    gzip --best --force -- "$rep/links.tsv"
    tar --create --file="$rep/dist.tar" --directory=dist/ftp "$piece"
  fi
  rm --recursive --force -- build dist
done <"$states"
