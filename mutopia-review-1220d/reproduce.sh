#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: reproduce.sh OUT PREP COMMIT PIECE
#
# Run in the dev shell of a clone of the project.  Checks out the parent of
# the update commit COMMIT, applies the hand edits of prep.sh PREP, converts
# each file of ftp/PIECE with convert-ly 2.26.0 as build-aux/engrave-piece.sh
# does, formats them with nix fmt, and writes to OUT/COMMIT.diff the
# difference from the commit.
set -o errexit -o nounset -o pipefail
out=$1 prep=$2 c=$3 dir=ftp/$4
here=$(dirname -- "$(readlink --canonicalize -- "${BASH_SOURCE[0]}")")
mkdir -p -- "$out"
git checkout --quiet --force "$c^"
bash "$here/prep.sh" "$prep"
# shellcheck source=/dev/null
source build-aux/piece-files.sh
series=$(series_of "$(lilypond --version | sed --quiet '1s/.* \([0-9][0-9.]*\).*/\1/p')")
declared=$(versions_of "$dir")
lowest=${declared%%$'\n'*}
{
  printf 'commit %s piece %s series %s lowest %s\n' "$c" "$dir" "$series" "$lowest"
  convert-ly --version | head -n 1
  while IFS= read -r file; do
    version=$(version_of "$file")
    from=()
    if [[ -z $version ]]; then
      version=$lowest
      from=(--from="$lowest" --no-version)
    fi
    if [[ $(series_of "$version") != "$series" ]]; then
      printf '== %s %s\n' "$file" "${from[*]}"
      convert-ly --loglevel=WARN --edit "${from[@]}" "$file" </dev/null 2>&1 || printf 'convert-ly failed on %s\n' "$file"
      rm --force -- "$file~"
    fi
  done < <(sources_under "$dir")
} >"$out/$c.log" 2>&1
nix fmt -- "$dir" >>"$out/$c.log" 2>&1 || true
git diff "$c" -- "$dir" >"$out/$c.diff" || true
git diff --stat "$c" -- "$dir" >"$out/$c.stat" || true
git checkout --quiet --force "$c"
