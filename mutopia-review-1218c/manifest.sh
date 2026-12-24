#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: manifest.sh PIECES
#
# Prints, for each piece listed in the file PIECES, the SHA-256 of each
# published file, of each member of each zip, and of its metadata without
# the seconds line, and the metadata itself without that line.
set -o errexit -o nounset -o pipefail
while IFS= read -r p; do
  printf '== %s\n' "$p"
  if [[ -d dist/ftp/$p ]]; then
    (cd "dist/ftp/$p" && find . -type f | LC_ALL=C sort | while IFS= read -r f; do
      printf 'file %s %s %s\n' "$(sha256sum <"$f" | cut -c1-16)" "$(stat --format=%s "$f")" "$f"
      if [[ $f == *.zip ]]; then
        unzip -Z1 "$f" | LC_ALL=C sort | while IFS= read -r m; do
          printf '  member %s %s\n' "$(unzip -p "$f" "$m" | sha256sum | cut -c1-16)" "$m"
        done
      fi
    done)
  else
    printf 'no output\n'
  fi
  if [[ -f build/meta/$p.scm ]]; then
    grep -v '^ (seconds ' "build/meta/$p.scm"
  else
    printf 'no meta\n'
  fi
done <"$1"
