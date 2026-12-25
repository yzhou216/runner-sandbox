#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: fmt.sh BASE HEAD OUT
#
# Runs nix fmt on the files that each commit of BASE..HEAD adds or
# changes, at that commit, and nix fmt on the whole tree at HEAD, and
# writes each diff that nix fmt leaves to OUT.
set -o errexit -o nounset -o pipefail
base=$1 head=$2 out=$3
mkdir -p "$out"
status=0
for c in $(git rev-list --reverse "$base..$head"); do
  git checkout --quiet "$c"
  mapfile -t changed < <(git diff --name-only --diff-filter=d "$c~1" "$c")
  printf '%s %s files\n' "$(git log -1 --format='%h %s' "$c")" "${#changed[@]}" | tee --append "$out/summary.txt"
  if ((${#changed[@]} > 0)); then
    nix fmt -- "${changed[@]}" >"$out/${c:0:9}.log" 2>&1 || echo "nix fmt exit $?" >>"$out/${c:0:9}.log"
  fi
  if ! git diff --exit-code >"$out/${c:0:9}.diff"; then
    echo "  CHANGED by nix fmt" | tee --append "$out/summary.txt"
    status=1
  fi
  git checkout --quiet -- .
done
git checkout --quiet "$head"
nix fmt >"$out/head-all.log" 2>&1 || echo "nix fmt exit $?" >>"$out/head-all.log"
if ! git diff --exit-code >"$out/head-all.diff"; then
  echo "head: whole tree CHANGED by nix fmt" | tee --append "$out/summary.txt"
  git diff --stat | tee --append "$out/summary.txt"
  status=1
else
  echo "head: whole tree unchanged by nix fmt" | tee --append "$out/summary.txt"
fi
exit "$status"
