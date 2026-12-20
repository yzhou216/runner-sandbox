#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Usage: rebuild3.sh MSGDIR
# Rebuilds treewide/syntax from 9b9afaa3c in the worktree (detached HEAD)
# for the sixth review: 65a770015 also removes the comments on
# fixed-alignment-extra-space, 5bd3df32c removes only #(Finger -1 .2 #t),
# the update is regenerated, and the messages of MSGDIR/<old hash>.txt
# replace those of their commits.
set -euo pipefail
SP=/tmp/claude-1000/-home-yiyu--t3-worktrees-MutopiaProject-t3-5265b08a-71959e29b352321a/1df4b100-f85b-46aa-a842-b819c0607abb/scratchpad
WT=/home/yiyu/.t3/worktrees/MutopiaProject/t3-5265b08a-71959e29b352321a
TF=/nix/store/ld3551xk16glmfnzfvl25yxsi2jaw8ng-treefmt/bin/treefmt
PY="nix shell nixpkgs#python3 --command python3 -I"
M=${1:?message directory}
P=ftp/ChopinFF/O25/PS-chopin-25-02/PS-chopin-25-02-lys
export GIT_COMMITTER_DATE="Sat Dec 19 12:00:00 2026 -0800"
cd "$WT"
[[ -z $(git status --porcelain) ]] || { echo "worktree not clean"; exit 1; }
git switch -q --detach 098525841

# Amend the last commit with $M/$1.txt if it exists
msg() {
  if [[ -f $M/$1.txt ]]; then git commit -q --amend -F "$M/$1.txt"; fi
  return 0
}
pick() {
  local c
  for c in "$@"; do
    git cherry-pick "$c" >/dev/null
    msg "$c"
  done
}

pick 383f8abe5 1b0e8ce62 feeb12846 bf53c2927 730492534 83ee71436
git cherry-pick 65a770015 >/dev/null
$PY "$SP/tools/fae-comments.py" "$P" >/dev/null
git add -A "$P"
git commit -q --amend --no-edit
msg 65a770015
# The next commits touch no comment: each takes the files of the old
# commit with the same comment lines removed
for c in afa5d5a31 bf29adbe2 45f2d10da 69aab4eb6 19a61fd12 31ca5710b 07dc6162b; do
  git checkout "$c" -- "$P"
  $PY "$SP/tools/fae-comments.py" "$P" >/dev/null
  git add -A "$P"
  git commit -q -C "$c"
  msg "$c"
done

# 5bd3df32c without the removal of #(Finger -1 0 #t)
for f in a4-PS-chopin-25-02-i letter-PS-chopin-25-02-i; do
  n=$(grep -c '^      #(Finger -1 \.2 #t)$' "$P/$f.ly")
  [[ $n == 1 ]] || { echo "$f: $n calls of Finger -1 .2"; exit 1; }
  sed --in-place '/^      #(Finger -1 \.2 #t)$/d' "$P/$f.ly"
done
git add -A "$P"
git commit -q -C 5bd3df32c
msg 5bd3df32c
pick 1860b1357

# Update, regenerated
bash "$SP/tools/ps-update.sh" "$P"
"$TF" "$P"/*.ly >/dev/null 2>&1
git add -A "$P"
git commit -q -C 7ad372018
msg 7ad372018

pick 39892d5f9
git cherry-pick fe2aa0c7b^..9b9afaa3c >/dev/null
git log --oneline 37e804ce2..HEAD | wc -l
git rev-parse HEAD
