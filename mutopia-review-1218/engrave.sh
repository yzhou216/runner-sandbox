#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: engrave.sh COMMIT PIECE...
#
# Checks out COMMIT in the clone in the current directory and runs
# make check-pieces for each PIECE with the flake's LilyPond, in the C
# locale as CI does.  Writes out.tar with dist/ftp, build/meta, and
# build/logs of the pieces.
set -o errexit -o nounset -o pipefail
commit=$1
shift
git fetch --quiet origin "$commit"
git checkout --quiet --detach "$commit"
git log -1 --format='checkout %H %s' | tee checkout.txt
status=0
for p in "$@"; do
  LC_ALL=C LANG=C nix develop --command make PIECES_UNDER="ftp/$p" check-pieces 2>&1 | tee --append make.log || status=1
done
nix develop --command lilypond --version | head -n 1 | tee --append checkout.txt
tar --create --file=out.tar checkout.txt make.log dist/ftp build/meta build/logs
exit "$status"
