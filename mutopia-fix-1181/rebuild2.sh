#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Usage: rebuild2.sh
# Rebuilds treewide/syntax from bf53c2927 in the worktree (detached HEAD):
# the PS-chopin-25-02 removals with 913748be0 left out, the new removals,
# the bar 68 fingering commits, the regenerated update, the pp override,
# and the 34 later commits.  A message file in msg2/ replaces the message
# of its commit.  The update's files are cached in update-cache/; delete
# it to regenerate them.
set -euo pipefail
SP=/tmp/claude-1000/-home-yiyu--t3-worktrees-MutopiaProject-t3-2bdfbc3c-a9ba479d4c9f97fd/a62c1cf0-c976-4edb-a5fc-ba6a0de69723/scratchpad
WT=/home/yiyu/.t3/worktrees/MutopiaProject/t3-2bdfbc3c-a9ba479d4c9f97fd
PY=/nix/store/phzh0ymkfypfmmcgcdmj6rhd73iypiax-python3-3.14.10/bin/python3
M=$SP/msg2
P=ftp/ChopinFF/O25/PS-chopin-25-02/PS-chopin-25-02-lys
export GIT_COMMITTER_DATE="Fri Dec 18 12:00:00 2026 -0800"
cd "$WT"
[[ -z $(git status --porcelain) ]] || { echo "worktree not clean"; exit 1; }
git switch -q --detach bf53c2927

# Cherry-pick commit $2, with the message of msg2/$1.txt if it exists
pick() {
  git cherry-pick --allow-empty "$2" >/dev/null
  [[ -f $M/$1.txt ]] && git commit -q --amend -F "$M/$1.txt"
  return 0
}
# Commit the changes of ed.py ops as a new commit with msg2/$1.txt
new() {
  local name=$1; shift
  "$PY" -I "$SP/tools/ed.py" "$P" "$@" >/dev/null
  git add -A "$P"
  GIT_AUTHOR_DATE="Fri Dec 18 12:00:00 2026 -0800" git commit -q -F "$M/$name.txt"
}

# Run ed.py ops and amend the last commit with msg2/$1.txt
amend() {
  local name=$1; shift
  "$PY" -I "$SP/tools/ed.py" "$P" "$@" >/dev/null
  git add -A "$P"
  git commit -q --amend -F "$M/$name.txt"
}

pick y1 05de5a246
git cherry-pick 681c59ba8 >/dev/null
amend y17 y63
git cherry-pick 0cd3dcc8e >/dev/null
amend fae fae63
git cherry-pick 65a9afe24 >/dev/null
"$PY" -I "$SP/tools/ed.py" "$P" mt mtw pc >/dev/null
git add -A "$P"
git commit -q --amend -F "$M/t.txt"
pick s 624cc2e53
pick d 30cc62859
new k k
new brk brk36
new num num
new ph ph
new fo fo
new ar ar

# Update
if [[ ! -d $SP/update-cache ]]; then
  bash "$SP/tools/ps-update.sh" "$P"
  /nix/store/ld3551xk16glmfnzfvl25yxsi2jaw8ng-treefmt/bin/treefmt "$P"/*.ly >/dev/null 2>&1
  mkdir "$SP/update-cache"
  cp "$P"/*.ly "$SP/update-cache/"
else
  cp "$SP/update-cache"/*.ly "$P/"
fi
git add -A "$P"
GIT_AUTHOR_DATE="Tue Dec 15 04:06:55 2026 -0800" git commit -q -F "$M/update.txt"

new pp pp
git cherry-pick 44cf6eda6..2a01ead38 >/dev/null
git log --oneline 37e804ce2..HEAD | wc -l
git rev-parse HEAD
