#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: reproduce.sh COMMIT PIECEDIR FROM OUTPREFIX
#
# Checks out the parent of COMMIT, runs convert-ly --edit of LilyPond
# 2.26.0 on every .ly and .ily file of PIECEDIR, with --from=FROM
# --no-version for a file that declares no version, then nix fmt on the
# files, and writes the difference against COMMIT to OUTPREFIX.diff.
set -o errexit -o nounset -o pipefail
commit=$1 dir=$2 from=$3 out=$4
git checkout --quiet "$commit^"
git log -1 --format='%H %s'
# shellcheck disable=SC2016
nix develop --command bash -c '
  set -o errexit -o nounset -o pipefail
  dir=$0 from=$1
  lilypond --version | head -n 1
  find "$dir" -type f \( -name "*.ly" -o -name "*.ily" \) -print0 | sort --zero-terminated |
    while IFS= read -r -d "" f; do
      if grep --quiet "\\\\version" "$f"; then
        convert-ly --edit --to=2.26.0 "$f" </dev/null
      else
        convert-ly --edit --from="$from" --no-version --to=2.26.0 "$f" </dev/null
      fi
      rm --force -- "$f~"
    done
  git ls-files --modified --others --exclude-standard -- "$dir" | xargs --no-run-if-empty nix fmt --
' "$dir" "$from"
git status --short -- "$dir"
git diff "$commit" -- "$dir" >"$out.diff"
git diff --stat "$commit" -- "$dir"
git checkout --quiet -- .
git clean --quiet --force -- "$dir"
