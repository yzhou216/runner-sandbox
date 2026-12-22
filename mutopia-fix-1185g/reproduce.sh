#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: reproduce.sh SESSION BASE HEAD PIECE TREEFMT OUT
#
# Makes each update commit of BASE..HEAD again from its parent, in a
# checkout of MutopiaProject: applies the hand edits before the conversion
# (SESSION/reproduce/pre/NAME.patch, if it has any), runs piece upgrade of
# the PIECE program, applies the hand edits after the conversion
# (SESSION/reproduce/post/NAME.patch, if there is one), formats the piece
# with TREEFMT, and compares the tree with the tree of the commit.  NAME is
# the path of the piece with __ for each slash.  An update commit is one
# whose subject ends with ": update to LilyPond 2.26" or ": DRAFT update".
# The messages of each piece go to OUT/NAME.log.  Fails if a tree differs.

set -o errexit -o nounset -o pipefail

session=$1 base=$2 head=$3 piece_tool=$4 treefmt=$5 out=$6
mkdir -p -- "$out/eng"
status=0
while read -r sha subject; do
  piece=${subject%%:*}
  name=${piece//\//__}
  log=$out/$name.log
  git checkout --quiet --detach "$sha^"
  pre=$session/reproduce/pre/$name.patch
  if grep --quiet '^diff --git' "$pre"; then
    git apply --index "$pre"
  fi
  "$piece_tool" upgrade --output="$out/eng" "ftp/$piece" </dev/null >"$log" 2>&1 ||
    printf 'piece upgrade exited with %s\n' "$?" >>"$log"
  if grep --quiet --extended-regexp 'convert-ly failed|ly reformat failed|cannot write' "$log"; then
    printf 'conversion failed: %s\n' "$piece"
    status=1
  fi
  git add --all -- "ftp/$piece"
  post=$session/reproduce/post/$name.patch
  if [[ -e $post ]]; then
    git apply --index "$post"
  fi
  "$treefmt" "ftp/$piece" </dev/null >>"$log" 2>&1
  git add --all -- "ftp/$piece"
  tree=$(git write-tree)
  want=$(git rev-parse "$sha^{tree}")
  if [[ $tree == "$want" ]]; then
    printf 'same tree %s: %s\n' "$want" "$piece"
  else
    printf 'different tree %s, not %s: %s\n' "$tree" "$want" "$piece"
    git diff --cached --stat "$sha" -- | tail -n 5
    status=1
  fi
  git reset --quiet --hard
  git clean --quiet --force -d -- ftp
done < <(git log --reverse --format='%H %s' "$base..$head" |
  grep --extended-regexp ': (update to LilyPond 2\.26|DRAFT update)$')
exit "$status"
