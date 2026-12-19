#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Usage: [EDITS=ps-edits-old.py] mkvar.sh NAME BASE OLDOP... -- NEWOP...
# Writes the sandbox variant NAME: PS-chopin-25-02 at BASE (old syntax) with
# the ed.py OLDOPs, updated with ps-update.sh and nix fmt, then the ed.py
# NEWOPs and nix fmt again.
set -euo pipefail
SP=/tmp/claude-1000/-home-yiyu--t3-worktrees-MutopiaProject-t3-2bdfbc3c-a9ba479d4c9f97fd/a62c1cf0-c976-4edb-a5fc-ba6a0de69723/scratchpad
WT=/home/yiyu/.t3/worktrees/MutopiaProject/t3-2bdfbc3c-a9ba479d4c9f97fd
PY=/nix/store/phzh0ymkfypfmmcgcdmj6rhd73iypiax-python3-3.14.10/bin/python3
# treefmt of the flake, as nix fmt runs it (nix eval --raw .#formatter.x86_64-linux)
TF=/nix/store/ld3551xk16glmfnzfvl25yxsi2jaw8ng-treefmt/bin/treefmt
PIECE=ChopinFF/O25/PS-chopin-25-02
P=ftp/$PIECE/PS-chopin-25-02-lys
V=$SP/sb/mutopia-fix-1181/variants
name=$1 base=$2; shift 2
old=() new=()
while (($#)) && [[ $1 != -- ]]; do old+=("$1"); shift; done
(($#)) && shift
new=("$@")
cd "$WT"
[[ -z $(git status --porcelain) ]] || { echo "worktree not clean"; exit 1; }
git switch -q --detach "$base"
# y:KEY=BAR,... ops go to ps-edit.py, the others to ed.py
yops=() eops=()
for op in "${old[@]}"; do [[ $op == y:* ]] && yops+=("$op") || eops+=("$op"); done
((${#yops[@]})) && "$PY" -I "$SP/tools/ps-edit.py" "$P" "${yops[@]}" | tr '\n' ' '
((${#eops[@]})) && "$PY" -I "$SP/tools/ed.py" "$P" "${eops[@]}" | tr '\n' ' '
bash "$SP/tools/ps-update.sh" "$P"
"$TF" "$P"/*.ly >/dev/null 2>&1
if ((${#new[@]})); then
  "$PY" -I "$SP/tools/ed.py" "$P" "${new[@]}" | tr '\n' ' '
  cp -r "$P" "$SP/prefmt-$name"
  "$TF" "$P"/*.ly >/dev/null 2>&1
  diff -r "$SP/prefmt-$name" "$P" >"$SP/fmtdiff-$name.txt" || echo "(fmt changed the new edits, see fmtdiff-$name.txt)"
  rm -rf -- "$SP/prefmt-$name"
fi
rm -rf -- "${V:?}/${name:?}"
mkdir -p "$V/$name/ftp/$PIECE"
cp -r "$P" "$V/$name/ftp/$PIECE/"
printf '%s\n' "$PIECE" >"$V/$name/pieces.txt"
git checkout -q -- "$P"
echo "-> $name"
