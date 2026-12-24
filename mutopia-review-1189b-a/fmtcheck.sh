#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: fmtcheck.sh OUT BASE HEAD
#
# Run in a clone of the project.  For each commit of BASE..HEAD, checks
# out the commit, runs nix fmt on the piece directory that its summary
# names, and writes to OUT/fmt.txt whether nix fmt changes anything, with
# the diff in OUT/SHA.fmt.diff.
set -o errexit -o nounset -o pipefail
out=$1 base=$2 head=$3
mkdir -p -- "$out"
for c in $(git rev-list --reverse "$base..$head"); do
  area=$(git log -1 --format=%s "$c" | cut --delimiter=: --fields=1)
  git checkout --quiet --force "$c"
  nix fmt -- "ftp/$area" >/dev/null 2>&1 || printf '%s nix fmt failed\n' "$c" >>"$out/fmt.txt"
  if git diff --quiet; then
    printf '%s %s clean\n' "$c" "$area" >>"$out/fmt.txt"
  else
    printf '%s %s CHANGES %s\n' "$c" "$area" "$(git diff --shortstat)" >>"$out/fmt.txt"
    git diff >"$out/$c.fmt.diff"
  fi
  git checkout --quiet --force "$c"
done
git checkout --quiet --force "$head"
