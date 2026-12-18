#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Usage: mk.sh NAME REV OP... ; writes the sandbox variant NAME: PS-chopin-25-02 at REV of the worktree with ps-edit.py OPs
set -euo pipefail
SP=/tmp/claude-1000/-home-yiyu--t3-worktrees-MutopiaProject-t3-9bfdf104-06ab9bc8bd0d68b7/cdef1c3b-7a2e-4126-b10d-a2e4bb143a4f/scratchpad; WT=/home/yiyu/.t3/worktrees/MutopiaProject/t3-9bfdf104-06ab9bc8bd0d68b7; PIECE=ChopinFF/O25/PS-chopin-25-02; V=/tmp/claude-1000/-home-yiyu--t3-worktrees-MutopiaProject-t3-9bfdf104-06ab9bc8bd0d68b7/cdef1c3b-7a2e-4126-b10d-a2e4bb143a4f/scratchpad/sb/mutopia-fix-1181/variants
name=$1 rev=$2; shift 2
rm -rf -- "${V:?}/${name:?}"
mkdir -p "$V/$name"
git -C "$WT" archive "$rev" "ftp/$PIECE" | tar -x -C "$V/$name"
printf '%s\n' "$PIECE" >"$V/$name/pieces.txt"
if (($#)); then /nix/store/phzh0ymkfypfmmcgcdmj6rhd73iypiax-python3-3.14.10/bin/python3 -I "$SP/tools/ps-edit.py" "$V/$name/ftp/$PIECE/PS-chopin-25-02-lys" "$@" | tr '\n' ' '; fi
echo "-> $name"
