#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: convert-check.sh LIST OUT  (run in the checkout of MutopiaProject)
#
# For each LilyPond file that the applied patch changes, converts a copy as
# build-aux/engrave-piece.sh does: when the lowest or the highest version
# that the piece declares is not of the 2.26 series, a file converts from
# its own version, or from the lowest one of the piece with --no-version
# when it declares none.  Then checks that the copy still holds every line
# that the patch adds.  Writes one line per file to OUT/convert-check.txt
# (file, version converted from or "kept", lines added, lines not kept) and
# fails if a line was not kept.

set -o errexit -o nounset -o pipefail

list=$1
out=$2
bom=$'\xef\xbb\xbf'
version_re="^(${bom})?[[:space:]]*\\\\version[[:space:]]*\"([0-9]+(\\.[0-9]+)*)\""
mkdir -p -- "$out/convert"

series_of() {
  [[ $1 =~ ^[0-9]+\.[0-9]+ ]] && printf '%s\n' "${BASH_REMATCH[0]}"
}

version_of() {
  sed -nE "/${version_re}/{s/${version_re}.*/\\2/p;q}" "$1"
}

: >"$out/convert-check.txt"
bad=0
while IFS= read -r file; do
  [[ $file =~ \.(ly|ily|lyi)$ ]] || continue
  # Old name of a renamed file
  [[ -f $file ]] || continue
  piece=
  while IFS= read -r p; do
    [[ -n $p && $file == ftp/$p/* ]] && piece=$p
  done <"$list"
  # File of a piece of another list
  [[ -n $piece ]] || continue
  declared=$(find "ftp/$piece" -type f \( -name '*.ly' -o -name '*.ily' -o -name '*.lyi' \) ! -name '.*' -print0 |
    xargs -r --null sed -nE "s/${version_re}.*/\\2/p" | sort -uV)
  lowest=${declared%%$'\n'*}
  highest=${declared##*$'\n'}
  copy=$out/convert/${file#ftp/}
  mkdir -p -- "$(dirname -- "$copy")"
  cp -- "$file" "$copy"
  from=kept
  if [[ $(series_of "$lowest") != 2.26 || $(series_of "$highest") != 2.26 ]]; then
    version=$(version_of "$copy")
    args=()
    if [[ -z $version ]]; then
      version=$lowest
      args=(--from="$lowest" --no-version)
    fi
    if [[ $(series_of "$version") != 2.26 ]]; then
      from=$version
      convert-ly --loglevel=WARN --edit "${args[@]}" "$copy" </dev/null 2>>"$out/convert/messages.txt"
    fi
  fi
  added=0
  missing=0
  while IFS= read -r line; do
    added=$((added + 1))
    if ! grep --quiet --line-regexp --fixed-strings -- "$line" "$copy"; then
      missing=$((missing + 1))
      printf 'not kept in %s: %s\n' "$file" "$line" >&2
    fi
  done < <(git diff --unified=0 -- "$file" | sed -n 's/^+\([^+]\)/\1/p')
  ((missing == 0)) || bad=1
  printf '%s %s %s %s\n' "$file" "$from" "$added" "$missing" | tee --append "$out/convert-check.txt"
done < <(git diff --name-only)
exit "$bad"
