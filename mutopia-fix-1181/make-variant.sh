#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Usage: make-variant.sh NAME COMMIT [EDIT...]
#
# Writes the variant NAME of PS-chopin-25-02 into the sandbox session: the
# piece at COMMIT of the repository (in the old syntax), with each EDIT
# applied in order, updated to LilyPond 2.26 with ps-update.sh, and
# formatted with nix fmt.  An EDIT is either revert:SHA, which reverts that
# commit, or py:EXPR, a Python edit run by ps-variant-edit.py.  With
# --as-is as COMMIT's prefix (asis:COMMIT), the piece is copied as it is,
# for a commit that already has the update.
set -euo pipefail
SP=/tmp/claude-1000/-home-yiyu--t3-worktrees-MutopiaProject-t3-0afcf684-2d3dccdd15d878cf/ee4317ed-3708-4a5d-bd81-635b125af425/scratchpad
WT=$SP/wt
OUT=$SP/sb2/mutopia-fix-1181/variants
PIECE=ChopinFF/O25/PS-chopin-25-02
P=ftp/$PIECE/PS-chopin-25-02-lys
name=$1 commit=$2
shift 2
cd "$WT"
git reset --quiet --hard
asis=false
if [[ $commit == asis:* ]]; then asis=true commit=${commit#asis:}; fi
git checkout --quiet --detach "$commit"
for edit in "$@"; do
  case $edit in
  revert:*) git -c rerere.enabled=false revert --no-edit --no-commit "${edit#revert:}" ;;
  py:*) nix shell nixpkgs#python3 --command python3 -I "$SP/tools/ps-variant-edit.py" "${edit#py:}" "$P" ;;
  *) echo "bad edit $edit" >&2; exit 2 ;;
  esac
done
if ! $asis; then
  LOG=$SP/conv-$name.log "$SP/tools/ps-update.sh" "$P"
  nix fmt -- "$P"/*.ly >/dev/null 2>&1
fi
target=$OUT/$name
mkdir -p "$target/ftp/ChopinFF/O25"
rm -rf -- "${target:?}/ftp/$PIECE"
cp -r "ftp/$PIECE" "$target/ftp/$PIECE"
printf '%s\n' "$PIECE" >"$target/pieces.txt"
git diff --stat HEAD | tail -1
git reset --quiet --hard
echo "variant $name from $commit $*"
