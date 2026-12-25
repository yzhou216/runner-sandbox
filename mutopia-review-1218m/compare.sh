#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: compare.sh STATES OUT
#
# STATES holds one directory per state, named sN-SHA in commit order, each
# with the dist/ftp, build/meta, and build/logs of the pieces.  Writes to
# OUT a manifest per state, with the SHA-256 of each published file and of
# each member of each zip, and to OUT/summary.txt the differences of each
# state from the one before and of the last from the first.
set -o errexit -o nounset -o pipefail
in=${1:?usage: compare.sh STATES OUT}
out=${2:?usage: compare.sh STATES OUT}
mkdir --parents -- "$out"
states=()
for s in "$in"/s*; do
  name=${s##*/}
  states+=("$name")
  (
    cd -- "$s/dist/ftp"
    find . -type f | LC_ALL=C sort | while IFS= read -r f; do
      printf '%s\t-\t%s\n' "$f" "$(sha256sum <"$f" | cut --characters=1-16)"
      if [[ $f == *.zip ]]; then
        unzip -Z1 "$f" | LC_ALL=C sort | while IFS= read -r m; do
          printf '%s\t%s\t%s\n' "$f" "$m" "$(unzip -p "$f" "$m" | sha256sum | cut --characters=1-16)"
        done
      fi
    done
  ) >"$out/$name.manifest"
  find "$s/build/meta" -name '*.scm' | LC_ALL=C sort | while IFS= read -r m; do
    printf '### %s\n' "${m#"$s"/}"
    cat -- "$m"
  done >"$out/$name.meta"
done

pair() {
  printf '=== %s -> %s\n' "$1" "$2"
  diff -- "$out/$1.manifest" "$out/$2.manifest" && printf 'manifests identical\n' || true
  diff -- "$out/$1.meta" "$out/$2.meta" && printf 'metadata identical\n' || true
}
{
  for ((i = 1; i < ${#states[@]}; i++)); do
    pair "${states[i - 1]}" "${states[i]}"
  done
  pair "${states[0]}" "${states[-1]}"
  for s in "${states[@]}"; do
    printf '=== status %s\n' "$s"
    grep --recursive --with-filename '^ (status' "$in/$s/build/meta" | sed "s|^$in/$s/build/meta/||"
    printf '=== logs %s\n' "$s"
    find "$in/$s/build/logs" -name '*.log' | LC_ALL=C sort | while IFS= read -r l; do
      printf '%s: %s lines\n' "${l#"$in/$s"/build/logs/}" "$(wc --lines <"$l")"
    done
  done
} >"$out/summary.txt"
cat -- "$out/summary.txt"
