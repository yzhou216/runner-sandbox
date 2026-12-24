#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: tree.sh TREE
#
# Checks out TREE in the clone of the project in the current directory:
# c0 to c4 are the base of pull request 1218 (master) and its four
# commits; mcheck is master with the engrave-piece.sh of the head, so the
# check runs on the pieces before the three piece commits.
set -o errexit -o nounset -o pipefail
c0=d3de81b29086be3399c10c38981746f092b582c2
c1=81ae0a181bca4c086cbe47ef6dd8103c6894a05d
c2=f6e652b39c880992caff3e446f73b99d1f8317ce
c3=27a855c038289fca4020dc0075fb81d6d74c996c
c4=feb69e398592b181ae971ad53fcdda3419095890
case $1 in
c0 | mcheck) rev=$c0 ;;
c1) rev=$c1 ;;
c2) rev=$c2 ;;
c3) rev=$c3 ;;
c4 | c4pnc | cases) rev=$c4 ;;
*)
  printf 'unknown tree %s\n' "$1" >&2
  exit 1
  ;;
esac
git fetch --quiet origin "$c4"
git checkout --quiet --detach "$rev"
if [[ $1 == mcheck ]]; then
  git checkout "$c4" -- build-aux/engrave-piece.sh
fi
git log -1 --format='checkout %H %s'
git status --short
