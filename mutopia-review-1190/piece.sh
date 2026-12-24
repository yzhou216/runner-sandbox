#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: piece.sh SESSION STATES.json PIECE OUT [ONLY]
#
# Run in a clone of the project.  Engraves each state of PIECE in
# STATES.json with the build of its commit and point-and-click, both
# papers, and keeps the build log, the metadata, the published files, the
# copy that LilyPond read, and the output of check-pieces and check-glyphs
# in OUT/pdfs/STATE.  ONLY, a list of states separated by spaces, limits
# the states engraved.
set -o errexit -o nounset -o pipefail
session=$1 states=$2 piece=$3 out=$4 only=${5:-}
mkdir -p -- "$out/pdfs"
jq --raw-output --arg p "$piece" --arg only "$only" '.[] | select(.piece == $p) | select($only == "" or (.state as $s | $only | split(" ") | index($s))) | [.state, .sha, .patch] | join(" ")' "$states" |
  while read -r state sha patch; do
    printf '::group::%s %s %s\n' "$state" "$sha" "$patch"
    git checkout --quiet --force "$sha"
    git clean --quiet --force -d -x -e /wrap
    if [[ -n $patch ]]; then
      git apply --verbose "$session/$patch"
    fi
    sed --in-place 's/--define-default=no-point-and-click/--define-default=point-and-click/' build-aux/engrave-piece.sh
    [[ $(grep --count -- '--define-default=point-and-click' build-aux/engrave-piece.sh) == 1 ]]
    find ftp -xtype l -delete
    start=$SECONDS
    # shellcheck disable=SC2016
    nix develop --command bash -c '
      export PATH=$PWD/wrap:$PATH
      make --keep-going --jobs=2 PIECES_UNDER="$1" pieces >/dev/null 2>&1 || true
      make PIECES_UNDER="$1" check-pieces >check-pieces.txt 2>&1; echo "check-pieces $?" >>check-pieces.txt
      make PIECES_UNDER="$1" check-glyphs >check-glyphs.txt 2>&1; echo "check-glyphs $?" >>check-glyphs.txt
    ' _ "$piece" || true
    echo "seconds $((SECONDS - start))"
    dir=$out/pdfs/$state
    mkdir -p -- "$dir/build/logs" "$dir/build/meta" "$dir/build/ly" "$dir/dist/ftp"
    cp check-pieces.txt check-glyphs.txt "$dir/build/" || true
    mkdir -p "$(dirname -- "$dir/build/logs/$piece")"
    cp "build/logs/$piece.log" "$dir/build/logs/$piece.log" 2>/dev/null || echo "no log for $state"
    mkdir -p "$(dirname -- "$dir/build/meta/$piece")" "$(dirname -- "$dir/dist/ftp/$piece")" "$(dirname -- "$dir/build/ly/$piece")"
    cp "build/meta/$piece.scm" "$dir/build/meta/$piece.scm" 2>/dev/null || true
    [[ ! -d dist/ftp/$piece ]] || cp --recursive "dist/ftp/$piece" "$dir/dist/ftp/$piece"
    [[ ! -d build/ly/$piece ]] || cp --recursive "build/ly/$piece" "$dir/build/ly/$piece"
    tail -n 5 check-pieces.txt
    echo '::endgroup::'
  done
git checkout --quiet --force "$(jq --raw-output --arg p "$piece" '[.[] | select(.piece == $p)] | last | .sha' "$states")"
