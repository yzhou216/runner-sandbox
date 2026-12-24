#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: reproduce.sh REPO UPDATE PIECE OUT
# Checks out the parent of UPDATE, runs convert-ly --edit --to=2.26.0 on
# every LilyPond file of PIECE (files without \version from the lowest
# \version of the piece, with --no-version), then nix fmt, and writes the
# differences to UPDATE: OUT/convert.diff (convert-ly only against UPDATE)
# and OUT/fmt.diff (convert-ly and nix fmt against UPDATE).
set -o errexit -o nounset -o pipefail
repo=$1 update=$2 piece=$3 out=$4
mkdir --parents "$out"
out=$(cd "$out" && pwd)
cd "$repo"
git checkout --quiet --force "$update^"
git clean --quiet --force -d -x -- "ftp/$piece"
mapfile -t files < <(find "ftp/$piece" -type f \( -name '*.ly' -o -name '*.ily' -o -name '*.lyi' \) | LC_ALL=C sort)
low=$(grep --no-filename --only-matching --extended-regexp '^\s*\\version\s*"[0-9.]+"' "${files[@]}" |
  grep --only-matching --extended-regexp '[0-9][0-9.]*' | sort --version-sort | head --lines=1)
echo "lowest version: $low" | tee "$out/lowest.txt"
for f in "${files[@]}"; do
  if grep --quiet --extended-regexp '^\s*\\version' "$f"; then
    nix develop --command convert-ly --edit --to=2.26.0 "$f" >>"$out/convert-log.txt" 2>&1 || echo "FAILED $f" >>"$out/convert-log.txt"
  else
    nix develop --command convert-ly --edit --from="$low" --to=2.26.0 --no-version "$f" >>"$out/convert-log.txt" 2>&1 || echo "FAILED $f" >>"$out/convert-log.txt"
  fi
done
find "ftp/$piece" -name '*~' -delete
git add --all -- "ftp/$piece"
git diff --cached "$update" -- "ftp/$piece" >"$out/convert.diff" || true
git diff --cached --stat "$update" -- "ftp/$piece" >"$out/convert.stat" || true
nix fmt -- "ftp/$piece" >"$out/fmt-run.txt" 2>&1 || true
git add --all -- "ftp/$piece"
git diff --cached "$update" -- "ftp/$piece" >"$out/fmt.diff" || true
git diff --cached --stat "$update" -- "ftp/$piece" >"$out/fmt.stat" || true
# What nix fmt changes in UPDATE itself
git reset --quiet --hard
git checkout --quiet --force "$update"
nix fmt -- "ftp/$piece" >/dev/null 2>&1 || true
git diff --stat -- "ftp/$piece" >"$out/update-fmt.stat"
git diff -- "ftp/$piece" >"$out/update-fmt.diff"
git reset --quiet --hard
