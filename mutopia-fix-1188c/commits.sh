#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: commits.sh PIECE (in a clone of the project)
#
# Builds PIECE (a path under ftp/) in the C locale at base.txt and each commit of
# base.txt..HEAD_SHA whose tree of the piece differs from the commit
# before, with make pieces and check-pieces, and prints the status of
# each and the status line of the meta file of the piece.
set -o errexit -o nounset -o pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
piece=$1
git config user.name sandbox
git config user.email sandbox@example.org
bash "$here/getcommit.sh" "$HEAD_SHA"
base=$(cat "$here/base.txt")
prev=
for c in "$base" $(git rev-list --reverse "$base..$HEAD_SHA"); do
  tree=$(git rev-parse "$c:ftp/$piece")
  if [[ $tree == "$prev" ]]; then
    printf '%s %s: piece unchanged\n' "${c:0:9}" "$(git log -1 --format=%s "$c")"
    continue
  fi
  prev=$tree
  git checkout --quiet --force --detach "$c"
  git clean --quiet -d --force -x -- ftp build dist
  entries=$(find "ftp/$piece" -mindepth 2 -maxdepth 2 -path '*-lys/*.ly' | wc -l)
  # shellcheck disable=SC2016
  out=$(LC_ALL=C LANG=C P=$piece nix develop --command bash -c '
    export LC_ALL=C LANG=C
    s1=0; make --keep-going --jobs="$(nproc)" PIECES_UNDER="ftp/$P" pieces >/tmp/make.log 2>&1 || s1=$?
    s2=0; make PIECES_UNDER="ftp/$P" check-pieces >>/tmp/make.log 2>&1 || s2=$?
    printf "pieces %s check-pieces %s" "$s1" "$s2"' 2>&1 | tail -n 1)
  meta=$(grep -h -E '^ \((status|files) ' "build/meta/$piece.scm" 2>/dev/null | tr -s ' \n' ' ' | cut -c1-200 || true)
  printf '%s %s: entries %s, %s, meta %s\n' "${c:0:9}" "$(git log -1 --format=%s "$c")" "$entries" "$out" "${meta:-none}"
  tail -n 5 /tmp/make.log | sed 's/^/    /'
done
