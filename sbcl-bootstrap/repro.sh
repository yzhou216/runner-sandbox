#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: repro.sh <tree>
#
# Builds pkgsi686Linux.sbcl from ./<tree> twice (nix-build, then
# nix-build --check) and lists the files that differ between the two builds,
# with the number of differing bytes, to tell apart differences that come
# from the bootstrap Lisp from those that any rebuild shows.
set -euo pipefail
tree=$1
mkdir -p logs

nix-build "./$tree" -A pkgsi686Linux.sbcl -o result 2>&1 | tail -5
out=$(readlink -f result)
if nix-build "./$tree" -A pkgsi686Linux.sbcl --check --keep-failed --no-out-link \
  > logs/check.log 2>&1; then
  echo "rebuild is identical" | tee logs/repro.txt
  exit 0
fi
tail -20 logs/check.log
[[ -d $out.check ]]
(cd "$out" && find . -type f | LC_ALL=C sort) | while read -r f; do
  if ! cmp -s "$out/$f" "$out.check/$f"; then
    printf '%s %s bytes differ\n' "$f" "$(cmp -l "$out/$f" "$out.check/$f" | wc -l)"
  fi
done | tee logs/repro.txt
