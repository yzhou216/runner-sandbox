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
# the diff in OUT/SHA.fmt.diff.  For the two DuyseFv commits that write
# lyric words as strings, it also makes only those edits on the parent,
# runs nix fmt, and writes to OUT/SHA.strings.diff the difference from
# the commit, which should be empty.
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
  case $(git log -1 --format=%s "$c") in
  "DuyseFv/vanduyse1: write the word"*)
    git checkout --quiet --force "$c^"
    sed --in-place 's/niet\."/"niet.\\""/' ftp/DuyseFv/vanduyse1/vanduyse1.ly
    nix fmt -- ftp/DuyseFv/vanduyse1 >/dev/null 2>&1 || true
    git diff "$c" -- ftp/DuyseFv/vanduyse1 >"$out/$c.strings.diff" || true
    git checkout --quiet --force "$c"
    ;;
  "DuyseFv/vanduyse6: write the words"*)
    git checkout --quiet --force "$c^"
    sed --in-place 's/heî?"/"heî?\\""/g; s/gaen\."/"gaen.\\""/g' ftp/DuyseFv/vanduyse6/vanduyse6.ly
    nix fmt -- ftp/DuyseFv/vanduyse6 >/dev/null 2>&1 || true
    git diff "$c" -- ftp/DuyseFv/vanduyse6 >"$out/$c.strings.diff" || true
    git checkout --quiet --force "$c"
    ;;
  esac
done
git checkout --quiet --force "$head"
