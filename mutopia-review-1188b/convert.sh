#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: convert.sh (in a clone of the project)
#
# For each update commit of the pull request, checks out its parent, runs
# convert-ly --edit --to=2.26.0 of LilyPond 2.26.0 on every LilyPond file
# of the piece (with --from=2.11.39 --no-version for files without a
# \version statement), then nix fmt, and writes to convert-out/ the
# difference from the update commit (the hand edits), its file list, and
# the messages of convert-ly.
set -o errexit -o nounset -o pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
mkdir -p convert-out
out=$PWD/convert-out
git config user.name sandbox
git config user.email sandbox@example.org
run() {
  local name=$1 commit=$2 dir=$3
  bash "$here/getcommit.sh" "$commit"
  git checkout --quiet --force --detach "$commit^"
  git clean --quiet -d --force -x -- "$dir"
  nix develop --command bash -c '
    set -o errexit -o nounset -o pipefail
    convert-ly --version | head -n 1
    find "$1" -type f \( -name "*.ly" -o -name "*.ily" \) -print0 | sort -z |
      while IFS= read -r -d "" f; do
        if grep -q "\\\\version" "$f"; then
          convert-ly --edit --to=2.26.0 "$f" >/dev/null 2>"$f.cl" || printf "FAILED %s\n" "$f"
        else
          convert-ly --edit --to=2.26.0 --from=2.11.39 --no-version "$f" >/dev/null 2>"$f.cl" || printf "FAILED %s\n" "$f"
        fi
        printf "== %s\n" "$f"; grep -v -E "^(Processing|Applying conversion)" "$f.cl" || true
        rm -f -- "$f.cl" "$f~"
      done' bash "$dir" >"$out/$name-convert-ly.txt" 2>&1
  nix fmt >"$out/$name-fmt.txt" 2>&1 || printf 'nix fmt failed\n' >>"$out/$name-fmt.txt"
  git status --short -- "$dir" | wc -l >"$out/$name-changed-by-tools.txt"
  # Hand edits: the commit minus the tool output
  git diff --stat "$commit" -- "$dir" >"$out/$name-hand.stat" || true
  git diff -R "$commit" -- "$dir" >"$out/$name-hand.diff" || true
  # Files changed by nix fmt outside the piece
  git status --short | grep -v -F -- "$dir" >"$out/$name-outside.txt" || true
  git checkout --quiet --force -- .
  git clean --quiet -d --force -- "$dir"
}
run D 2323b31390c1e87831b3218ad05e41e883723260 ftp/CharpentierMA/H490/DavidEtJonathas
run H fc4b5323ae9489c96f986e5747d3b331faf28a5f ftp/RameauJP/HippolyteEtAricie
ls -l "$out"
