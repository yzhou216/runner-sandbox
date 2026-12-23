#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: pair.sh NAME OUT
#
# Engraves the pieces of pair NAME of pairs.tsv, whose lines hold a name,
# a mode, the subject of a commit of the branch series, and its pieces,
# separated by tabs, on two sides, with point-and-click on, and moves the
# dist and build directories of each into OUT/before and OUT/after.  In
# mode parent the sides are the parent of the commit and the commit; in
# mode revert they are the head of series with the commit reverted and
# the head of series, for a commit whose piece does not engrave before a
# later commit; in mode patch they are the head of series with
# patches/NAME.patch applied, which undoes the commit in the syntax of
# the head where a revert does not apply, and the head of series.  Run
# it in the checkout that tree.sh head made, in the shell of nix
# develop, with wrap.sh's lilypond first on the PATH.
set -o errexit -o nounset -o pipefail
here=$(dirname -- "$(readlink -f -- "$0")")
base=$(cat -- "$here/base.txt")
name=$1 out=$2
line=$(NAME=$name awk -F '\t' '$1 == ENVIRON["NAME"]' "$here/pairs.tsv")
[[ -n $line ]]
mode=$(cut -f 2 <<<"$line")
subject=$(cut -f 3 <<<"$line")
read -r -a pieces <<<"$(cut -f 4 <<<"$line")"
commit=$(git log --format='%H%x09%s' "$base..series" | SUBJECT=$subject awk -F '\t' '$2 == ENVIRON["SUBJECT"] { print $1 }')
[[ $(wc -w <<<"$commit") == 1 ]]
printf '%s\n' "${pieces[@]}" >"$out.pieces"
for side in before after; do
  git checkout --quiet --force series
  case $mode/$side in
  parent/before) git checkout --quiet --force "$commit^" ;;
  parent/after) git checkout --quiet --force "$commit" ;;
  revert/before) git -c user.name=pair -c user.email=pair@example.org revert --no-commit "$commit" ;;
  revert/after) ;;
  patch/before) git apply "$here/patches/$name.patch" ;;
  patch/after) ;;
  *) exit 1 ;;
  esac
  printf '%s %s: ' "$mode" "$side"
  git log -1 --format='%H %s'
  git status --short -- ftp
  bash "$here/pnc.sh" >/dev/null
  for p in "${pieces[@]}"; do find "ftp/$p" -xtype l -print -delete; done
  make --keep-going --jobs="$(nproc)" PIECES_UNDER="${pieces[*]}" pieces || true
  status=0
  make PIECES_UNDER="${pieces[*]}" check-pieces || status=$?
  printf '%s check-pieces %s\n' "$side" "$status"
  mkdir --parents -- "$out/$side" dist build
  mv -- dist build "$out/$side/"
  git reset --quiet --hard
  git revert --quit 2>/dev/null || true
done
git checkout --quiet --force series
