#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: convert.sh DIR
#
# Converts the piece directory DIR in place as convert_tree of
# build-aux/engrave-piece.sh does (convert-ly --edit of LilyPond 2.26.0 of
# the flake, each file from its version, or from the lowest version of the
# piece with --no-version), then runs nix fmt on it, as reproduce.sh does.
set -o errexit -o nounset -o pipefail
dir=$1
[[ -n $dir && -d $dir ]]
# shellcheck disable=SC2016
DIR=$dir nix develop --command bash -c '
  set -o errexit -o nounset -o pipefail
  source build-aux/piece-files.sh
  series=2.26
  declared=$(versions_of "$DIR")
  lowest=$(head -n 1 <<<"$declared")
  highest=$(tail -n 1 <<<"$declared")
  printf "convert %s: lowest %s highest %s\n" "$DIR" "$lowest" "$highest"
  if [[ $(series_of "$lowest") != "$series" || $(series_of "$highest") != "$series" ]]; then
    while IFS= read -r file; do
      version=$(version_of "$file")
      from=()
      if [[ -z $version ]]; then
        version=$lowest
        from=(--from="$lowest" --no-version)
      fi
      if [[ $(series_of "$version") != "$series" ]]; then
        convert-ly --loglevel=ERROR --edit "${from[@]}" "$file" </dev/null || printf "convert-ly failed on %s\n" "$file"
        rm --force -- "$file~"
      fi
    done < <(sources_under "$DIR")
  fi'
nix fmt -- "$dir" || printf 'nix fmt failed\n'
