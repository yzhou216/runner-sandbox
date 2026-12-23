#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Regenerate the update of PS-chopin-25-02 to LilyPond 2.26 from the files
# of commit $1 into directory $2: convert-ly 2.26.0, the hand edits of the
# update, and nix fmt, in the worktree, which is restored afterwards
set -euo pipefail
parent=$1 out=$2
regen=/tmp/claude-1000/-home-yiyu--t3-worktrees-MutopiaProject-t3-8158d99a-bf3287768016e93b/2b2c54c3-f84f-46e6-a973-fef909d8cd73/scratchpad/regen
py=/nix/store/x5mfqqq7awzddyjwzdqajfixajkxm7x3-python3-3.14.10-env/bin/python3
cly=/nix/store/90pqp6y52ma21z20mz727377drazd814-lilypond-2.26.0/bin/convert-ly
d=ftp/ChopinFF/O25/PS-chopin-25-02/PS-chopin-25-02-lys
cd /home/yiyu/.t3/worktrees/MutopiaProject/t3-8158d99a-bf3287768016e93b
mkdir -p "$out/src"
files=()
for f in a4-chopin-25-02-wfp letter-chopin-25-02-wfp a4-PS-chopin-25-02-i letter-PS-chopin-25-02-i; do
  git show "$parent:$d/$f.ly" >"$out/src/$f.ly"
  "$cly" --to=2.26.0 "$out/src/$f.ly" >"$d/$f.ly" 2>"$out/src/$f.log"
  files+=("$d/$f.ly")
done
"$py" -I "$regen/handedits.py" "${files[@]}"
nix fmt -- "${files[@]}" 2>"$out/fmt.log"
for f in "${files[@]}"; do cp "$f" "$out/"; done
git checkout HEAD -- "$d"
git status --short
