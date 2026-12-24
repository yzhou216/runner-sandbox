#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Engraves PIECES at each commit SHA with that commit's engrave-piece.sh
# (A4 and letter), in a worktree of the MutopiaProject checkout in the
# current directory, and writes OUT/SHA/: meta, logs, sha256 of every
# output file and of every member of the zips except the sources.
# Usage (in nix develop): engrave.sh OUT SHA... -- PIECE...
set -o errexit -o nounset -o pipefail
out=$1
shift
shas=()
while [[ $1 != -- ]]; do shas+=("$1"); shift; done
shift
LILYPOND_VERSION=$(lilypond --version | sed -n -E '1s/^GNU LilyPond ([0-9][0-9.]*).*/\1/p')
export LILYPOND_VERSION
root=$PWD
for sha in "${shas[@]}"; do
  wt=$root/../wt-$sha
  git worktree add --detach "$wt" "$sha" >/dev/null
  o=$out/$sha
  mkdir -p "$o"
  for p in "$@"; do
    safe=${p//\//_}
    (cd "$wt" && build-aux/engrave-piece.sh "$p" "$o/dist/$safe" "$o/$safe.scm" "$o/$safe.log" "$o/ly/$safe") || echo "EXIT $? $p" >>"$o/exit.txt"
    if [[ -d $o/dist/$safe ]]; then
      (cd "$o/dist/$safe" && for f in *; do
        case $f in
          *.zip) mkdir -p "../../unz/$safe/$f" && unzip -q -o "$f" -d "../../unz/$safe/$f" ;;
        esac
      done)
      (cd "$o/dist/$safe" && sha256sum -- *) >"$o/$safe.sha256"
      [[ ! -d $o/unz/$safe ]] || (cd "$o/unz/$safe" && find . -type f | LC_ALL=C sort | xargs -d '\n' sha256sum) >>"$o/$safe.sha256"
    fi
  done
  rm -rf "$o/ly" "$o/unz"
done
