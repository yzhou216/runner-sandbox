#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Engraves PIECES with engrave-piece.sh in the checkout in the current
# directory into OUT
set -o nounset -o pipefail
out=$1
shift
export LILYPOND_VERSION
LILYPOND_VERSION=$(lilypond --version | sed --quiet --regexp-extended '1s/^GNU LilyPond ([0-9][0-9.]*).*/\1/p')
for p in "$@"; do
  build-aux/engrave-piece.sh "$p" "$out/dist/$p" "$out/meta/$p.scm" "$out/logs/$p.log" "$out/ly/$p"
  printf '=== %s rc=%s %s\n' "$p" "$?" "$(grep -o '(status . [a-z]*)' "$out/meta/$p.scm")"
  sed 's/^/    /' "$out/logs/$p.log"
done
