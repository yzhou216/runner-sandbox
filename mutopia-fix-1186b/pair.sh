#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: pair.sh NAME OUT
#
# Engraves the pieces of pair NAME of pairs.tsv, whose lines hold a name,
# the subject of a commit of the branch series, and its pieces, separated
# by tabs, at the parent of that commit and at the commit, with
# point-and-click on, and moves the dist and build directories of each
# into OUT/before and OUT/after.  Run it in the checkout that tree.sh
# head made, in the shell of nix develop, with wrap.sh's lilypond first
# on the PATH.
set -o errexit -o nounset -o pipefail
here=$(dirname -- "$(readlink -f -- "$0")")
base=$(cat -- "$here/base.txt")
name=$1 out=$2
line=$(awk -F '\t' -v n="$name" '$1 == n' "$here/pairs.tsv")
[[ -n $line ]]
subject=$(cut -f 2 <<<"$line")
read -r -a pieces <<<"$(cut -f 3 <<<"$line")"
commit=$(git log --format='%H%x09%s' "$base..series" | awk -F '\t' -v s="$subject" '$2 == s { print $1 }')
[[ $(wc -w <<<"$commit") == 1 ]]
printf '%s\n' "${pieces[@]}" >"$out.pieces"
for side in before after; do
  rev=$commit
  [[ $side == before ]] && rev=$commit^
  git checkout --quiet --force "$rev"
  git log -1 --format="$side %H %s"
  bash "$here/pnc.sh" >/dev/null
  for p in "${pieces[@]}"; do find "ftp/$p" -xtype l -print -delete; done
  make --keep-going --jobs="$(nproc)" PIECES_UNDER="${pieces[*]}" pieces || true
  status=0
  make PIECES_UNDER="${pieces[*]}" check-pieces || status=$?
  printf '%s check-pieces %s\n' "$side" "$status"
  mkdir --parents -- "$out/$side"
  mv -- dist build "$out/$side/"
done
git checkout --quiet --force series
