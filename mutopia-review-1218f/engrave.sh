#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: engrave.sh OUT PIECE...
#
# Engraves the pieces with the build of the checkout in the current
# directory, in the shell of its nix develop, with LilyPond labelled per
# run, and copies the published files, the metadata, the log, and the
# compiled copy of each piece into OUT.
set -o errexit -o nounset -o pipefail
out=$1
shift
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
mkdir -p -- "$out"
git log -1 --format='checkout %H %T %s' | tee "$out/tree.txt"
git status --porcelain | tee --append "$out/tree.txt"
for p in "$@"; do find "ftp/$p" -xtype l -print -delete; done
pieces="$*"
# shellcheck disable=SC2016
PIECES=$pieces HERE=$here nix develop --command bash -c '
  bash "$HERE/wrap.sh" "$RUNNER_TEMP/wrap"
  export PATH=$RUNNER_TEMP/wrap:$PATH
  lilypond --version | head -n 1
  make --keep-going --jobs="$(nproc)" PIECES_UNDER="$PIECES" pieces
  status=0
  make PIECES_UNDER="$PIECES" check-pieces || status=$?
  printf "check-pieces %s\n" "$status"' 2>&1 | tee "$out/make.log"
for p in "$@"; do
  mkdir -p -- "$out/dist/$p" "$out/meta/$(dirname -- "$p")" "$out/logs/$(dirname -- "$p")" "$out/ly/$p"
  cp -r -- "dist/ftp/$p/." "$out/dist/$p/" || true
  cp -- "build/meta/$p.scm" "$out/meta/$p.scm" || true
  cp -- "build/logs/$p.log" "$out/logs/$p.log" || true
  cp -r -- "build/ly/$p/." "$out/ly/$p/" || true
done
