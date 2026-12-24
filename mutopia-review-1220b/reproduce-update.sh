#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: reproduce-update.sh OUT COMMIT:PIECE...
#
# Run in the dev shell of a clone of the project.  For each update commit,
# checks out its parent, deletes each line #(ly:set-option 'old-relative),
# converts the files of the piece as build-aux/engrave-piece.sh does
# (convert_tree), formats them with nix fmt, and writes to OUT/SHA.diff the
# difference from the commit, which should hold only the octave edits that
# its message lists, to OUT/SHA.log the messages of convert-ly, and to
# OUT/SHA.fmt.diff what nix fmt changes in the output of convert-ly.
set -o errexit -o nounset -o pipefail
out=$1
shift
mkdir -p -- "$out"
for arg in "$@"; do
  c=${arg%%:*}
  dir=ftp/${arg#*:}
  git checkout --quiet --force "$c^"
  grep --recursive --line-number --fixed-strings "#(ly:set-option 'old-relative)" "$dir" >"$out/$c.oldrel" || true
  find "$dir" -name '*.ly' -exec sed --in-place "/^#(ly:set-option 'old-relative)\$/d" {} +
  # shellcheck source=/dev/null
  source build-aux/piece-files.sh
  series=$(series_of "$(lilypond --version | sed --quiet '1s/.* \([0-9][0-9.]*\).*/\1/p')")
  declared=$(versions_of "$dir")
  lowest=${declared%%$'\n'*}
  {
    printf 'commit %s piece dir %s series %s lowest %s\n' "$c" "$dir" "$series" "$lowest"
    printf 'declared: %s\n' "$(printf '%s ' $declared)"
    while IFS= read -r file; do
      version=$(version_of "$file")
      from=()
      if [[ -z $version ]]; then
        version=$lowest
        from=(--from="$lowest" --no-version)
      fi
      printf '== %s %s %s\n' "$file" "$version" "${from[*]}"
      if [[ $(series_of "$version") != "$series" ]]; then
        convert-ly --loglevel=WARN --edit "${from[@]}" "$file" </dev/null 2>&1 || printf 'convert-ly failed on %s\n' "$file"
        rm --force -- "$file~"
      fi
    done < <(sources_under "$dir")
  } >"$out/$c.log" 2>&1
  conv=$(mktemp --directory)
  cp --recursive -- "$dir/." "${conv:?}/"
  nix fmt -- "$dir" >>"$out/$c.log" 2>&1 || true
  diff --recursive --unified -- "$conv" "$dir" >"$out/$c.fmt.diff" || true
  rm --recursive --force -- "${conv:?}"
  git diff "$c" -- "$dir" >"$out/$c.diff" || true
  git diff --stat "$c" -- "$dir" >"$out/$c.stat" || true
  git checkout --quiet --force "$c"
done
