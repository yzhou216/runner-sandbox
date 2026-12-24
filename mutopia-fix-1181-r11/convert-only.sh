#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Converts the LilyPond files of a piece directory in place as convert_tree
# of build-aux/engrave-piece.sh does, without nix fmt.  Run it in the dev
# shell at the root of the project.
# Usage: convert-only.sh DIR  (run inside nix develop at the repo root)
set -o errexit -o nounset -o pipefail
DIR=$1
source build-aux/piece-files.sh
series=2.26
declared=$(versions_of "$DIR")
lowest=$(head -n 1 <<<"$declared")
while IFS= read -r file; do
  version=$(version_of "$file")
  from=()
  if [[ -z $version ]]; then version=$lowest; from=(--from="$lowest" --no-version); fi
  if [[ $(series_of "$version") != "$series" ]]; then
    convert-ly --loglevel=ERROR --edit "${from[@]}" "$file" </dev/null || printf 'convert-ly failed on %s\n' "$file"
    rm --force -- "$file~"
  fi
done < <(sources_under "$DIR")
