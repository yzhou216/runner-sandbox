#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Rebuilds treewide/syntax as branch rebuild: the Y-offset removal before
# 0ec0201f1, the text, text crescendo, and dynamic offset removals after it,
# the update regenerated from convert-ly, ps-edits.py, and nix fmt, and the
# rest of the branch.
set -euo pipefail
SP=/tmp/claude-1000/-home-yiyu--t3-worktrees-MutopiaProject-t3-9bfdf104-06ab9bc8bd0d68b7/cdef1c3b-7a2e-4126-b10d-a2e4bb143a4f/scratchpad
PY=/nix/store/phzh0ymkfypfmmcgcdmj6rhd73iypiax-python3-3.14.10/bin/python3
P=ftp/ChopinFF/O25/PS-chopin-25-02/PS-chopin-25-02-lys
X=$SP/sb/mutopia-fix-1181/variants/x/ftp/ChopinFF/O25/PS-chopin-25-02/PS-chopin-25-02-lys
cd /home/yiyu/.t3/worktrees/MutopiaProject/t3-9bfdf104-06ab9bc8bd0d68b7
git reset -q --hard
git switch -q --force-create rebuild 05de5a246
ed() { "$PY" -I "$SP/tools/ps-edit.py" "$P" "$@" >/dev/null; }
ed y:a4w=20,23,26,29,63 y:lw=20,23,26,29,63 y:a4i=20,26,29 y:li=23,32,36,39
git add -- "$P"; git commit -q --cleanup=whitespace -F "$SP/msg/y.txt"
git -c rerere.enabled=false cherry-pick -X ours 0ec0201f1 >/dev/null
rm -rf -- "$SP/exp"; mkdir -p "$SP/exp"
git archive 0ec0201f1 "$P" | tar -x -C "$SP/exp"
"$PY" -I "$SP/tools/ps-edit.py" "$SP/exp/$P" y:a4w=20,23,26,29,63 y:lw=20,23,26,29,63 y:a4i=20,26,29 y:li=23,32,36,39 >/dev/null
diff -r "$SP/exp/$P" "$P" >/dev/null || { echo "fae tree differs"; exit 1; }
git commit -q --amend --cleanup=whitespace -F "$SP/msg/fae.txt"
ed t:18 t:19 t:36@a4w t:40 t:51
git add -- "$P"; git commit -q --cleanup=whitespace -F "$SP/msg/t.txt"
ed s
git add -- "$P"; git commit -q --cleanup=whitespace -F "$SP/msg/s.txt"
ed d:16@a4w,lw d:43@a4w,lw d:45@a4w,lw d:64@a4w,lw
git add -- "$P"; git commit -q --cleanup=whitespace -F "$SP/msg/d.txt"
LOG=$SP/conv-final.log bash "$SP/tools/ps-update.sh" "$P"
nix fmt -- "$P"/*.ly >/dev/null 2>&1
diff -r "$X" "$P" >/dev/null || { echo "update differs from variant x"; exit 1; }
git add -- "$P"; git commit -q --cleanup=whitespace -C a2d094dc7
git -c rerere.enabled=false cherry-pick a2d094dc7..c03538658 >/dev/null
git diff --quiet c03538658 HEAD -- . ":!$P" || { echo "other files differ"; exit 1; }
diff -r "$X" "$P" >/dev/null || { echo "final differs from variant x"; exit 1; }
git rev-list --count 37e804ce2..HEAD
git log --oneline -1
