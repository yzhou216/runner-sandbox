#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: fmtcheck.sh OUT COMMIT...
#
# For each commit, runs nix fmt on the files that it adds or changes and
# reports whether nix fmt changes anything.
set -o nounset -o pipefail
out=$1
shift
mkdir -p -- "$out"
for c in "$@"; do
  git checkout --quiet --force "$c"
  mapfile -t files < <(git diff --name-only --diff-filter=AMR "$c^" "$c")
  if ((${#files[@]})); then
    nix fmt -- "${files[@]}" >"$out/$c.log" 2>&1 || echo "nix fmt failed at $c"
  fi
  if [[ -n $(git status --porcelain) ]]; then
    echo "CHANGED $c $(git log -1 --format=%s "$c")"
    git diff >"$out/$c.diff"
  else
    echo "clean $c"
  fi
  git checkout --quiet --force "$c"
  git clean --force -d --quiet
done
