#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: conv.sh PIECEDIR DROPPBS
#
# Run in the dev shell at the root of a checkout of the project.  Converts
# every LilyPond file of PIECEDIR as convert_tree of
# build-aux/engrave-piece.sh does, then makes the hand edit of the update
# commit of DvorakA/O95/Sym9 (46571bdd5): the argument mc of trCueWhile in
# header.ily is a pitch.  With DROPPBS true it also deletes the settings
# of page-breaking-system-system-spacing, as cab7cf643 does, without
# which the converted files do not engrave.
set -o errexit -o nounset -o pipefail
dir=$1
droppbs=$2
# shellcheck source=/dev/null
source build-aux/piece-files.sh
series=$(series_of "$(lilypond --version | sed --quiet '1s/.* \([0-9][0-9.]*\).*/\1/p')")
declared=$(versions_of "$dir")
lowest=${declared%%$'\n'*}
while IFS= read -r file; do
  version=$(version_of "$file")
  from=()
  if [[ -z $version ]]; then
    version=$lowest
    from=(--from="$lowest" --no-version)
  fi
  if [[ $(series_of "$version") != "$series" ]]; then
    convert-ly --loglevel=WARN --edit "${from[@]}" "$file" </dev/null || printf 'convert-ly failed on %s\n' "$file"
    rm --force -- "$file~"
  fi
done < <(sources_under "$dir")
header=$dir/Sym9-lys/header.ily
[[ $(grep --count --fixed-strings '(string? string? ly:dir? ly:music? ly:music?)' "$header") == 1 ]]
sed --in-place 's/(string? string? ly:dir? ly:music? ly:music?)/(string? string? ly:dir? ly:pitch? ly:music?)/' "$header"
if [[ $droppbs == true ]]; then
  sed --in-place '/page-breaking-system-system-spacing/d' "$dir"/Sym9-lys/{brass,percussion,strings,woods}.ly
fi
grep --recursive --count 'page-breaking-system-system-spacing' "$dir" || true
git diff --stat -- "$dir" | tail -n 3
