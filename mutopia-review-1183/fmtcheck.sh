#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: fmtcheck.sh OUT BASE HEAD
#
# Run in a clone of the project.  For each commit of BASE..HEAD, checks
# out the commit, runs nix fmt on the LilyPond files that the commit adds
# or changes, and writes to OUT/fmt.txt whether nix fmt changes anything,
# with the diff in OUT/SHA.fmt.diff.
set -o errexit -o nounset -o pipefail
out=$1 base=$2 head=$3
mkdir -p -- "$out"
: >"$out/fmt.txt"
for c in $(git rev-list --reverse "$base..$head"); do
  git checkout --quiet --force "$c"
  mapfile -t files < <(git diff-tree --no-commit-id --name-only --diff-filter=AMR -r "$c" | grep --extended-regexp '\.i?ly$' || true)
  if ((${#files[@]} == 0)); then
    printf '%s no LilyPond files\n' "$c" >>"$out/fmt.txt"
    continue
  fi
  nix fmt -- "${files[@]}" >/dev/null 2>&1 || printf '%s nix fmt failed\n' "$c" >>"$out/fmt.txt"
  if git diff --quiet; then
    printf '%s clean %s files\n' "$c" "${#files[@]}" >>"$out/fmt.txt"
  else
    printf '%s CHANGES %s\n' "$c" "$(git diff --shortstat)" >>"$out/fmt.txt"
    git diff >"$out/$c.fmt.diff"
  fi
  git checkout --quiet --force "$c"
done
git checkout --quiet --force "$head"
