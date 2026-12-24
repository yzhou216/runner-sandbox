#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: engrave.sh NAME REV [BUILDAUX_REV] [edge]
# Engraves the pieces of PR 1218 and a control piece at REV of
# MutopiaProject, with build-aux/ from BUILDAUX_REV if given, into out/NAME.
set -o errexit -o nounset -o pipefail -o xtrace
name=$1 rev=$2 buildaux=${3:-} edge=${4:-}
here=$(cd "$(dirname "$0")" && pwd)
pieces="MozartWA/KV299/Mozart-Concerto ElgarE/there-is-sweet-music WadeJF/adeste BachJS/BWV776/bach-invention-05"
git clone --quiet --filter=blob:none https://github.com/MutopiaProject/MutopiaProject.git m
cd m
git checkout --quiet --detach "$rev"
if [[ -n $buildaux ]]; then
  git checkout "$buildaux" -- build-aux
fi
if [[ $edge == edge ]]; then
  bash "$here/edge-pieces.sh"
  pieces="$pieces BachJS/BWV776/zz-e1 BachJS/BWV776/zz-e2 BachJS/BWV776/zz-e3 BachJS/BWV776/zz-e4 BachJS/BWV776/zz-e5 BachJS/BWV776/zz-e6"
fi
git log -1 --format='%H %s' | tee ../rev.txt
git status --short | tee --append ../rev.txt
nix develop --command bash -c "lilypond --version | head -1; make --keep-going --jobs=4 pieces PIECES_UNDER='$pieces'" 2>&1 | tee ../make.log
if [[ $edge == edge ]]; then
  # Failure of Guile on the catalog
  printf '(\n' >>catalog/composers.scm
  mkdir g
  set +o errexit
  nix develop --command env LILYPOND_VERSION=2.26.0 build-aux/engrave-piece.sh BachJS/BWV776/bach-invention-05 g/out g/meta.scm g/log g/ly >../guile.log 2>&1
  printf 'exit status %s\n' "$?" >>../guile.log
  set -o errexit
  ls -la g >>../guile.log 2>&1
  git checkout -- catalog/composers.scm
fi
cd ..
mkdir -p "out/$name"
cp rev.txt make.log "out/$name/"
[[ ! -f guile.log ]] || cp guile.log "out/$name/"
tar --create --file="out/$name/build.tar" -C m dist build/meta build/logs
