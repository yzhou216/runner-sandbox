#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: reproduce.sh COMMIT PIECE OUT
# In a clone of the project at COMMIT's parent, run convert-ly on the files
# of ftp/PIECE as build-aux/engrave-piece.sh does in its scratch copy,
# format the changed files with nix fmt, and write to OUT the messages of
# convert-ly and the difference from COMMIT.
set -o errexit -o nounset -o pipefail
commit=$1 piece=$2 out=$3
mkdir --parents "$out"
git checkout --quiet --detach "$commit^"
# shellcheck disable=SC2016
nix develop --command bash -c '
  set -o errexit -o nounset -o pipefail
  source build-aux/piece-files.sh
  dir=ftp/$1
  series=$(series_of "$(lilypond --version | sed -n "1s/.* \([0-9.]*\) .*/\1/p")")
  declared=$(versions_of "$dir")
  lowest=${declared%%$'"'"'\n'"'"'*}
  printf "series %s lowest %s\n" "$series" "$lowest"
  while IFS= read -r file; do
    version=$(version_of "$file")
    from=()
    if [[ -z $version ]]; then
      version=$lowest
      from=(--from="$lowest" --no-version)
    fi
    if [[ $(series_of "$version") != "$series" ]]; then
      printf "== %s %s\n" "$file" "${from[*]}"
      convert-ly --loglevel=WARN --edit "${from[@]}" "$file" </dev/null 2>&1 || printf "convert-ly failed on %s\n" "$file"
      rm --force -- "$file~"
    fi
  done < <(sources_under "$dir")
' bash "$piece" >"$out/convert.log" 2>&1
mapfile -t changed < <(git diff --name-only -- "ftp/$piece")
printf '%s\n' "${changed[@]}" >"$out/changed.txt"
nix fmt -- "${changed[@]}" >"$out/fmt.log" 2>&1 || true
git add --all -- "ftp/$piece"
git diff --cached --binary "$commit" -- "ftp/$piece" >"$out/diff-from-commit.patch"
git diff --cached --stat "$commit" -- "ftp/$piece" >"$out/diff-stat.txt"
git diff --cached --stat HEAD -- "ftp/$piece" >"$out/changed-stat.txt"
git reset --quiet --hard
wc --bytes "$out/diff-from-commit.patch"
