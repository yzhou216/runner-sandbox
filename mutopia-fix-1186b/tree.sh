#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: tree.sh TREE
#
# Turns the checkout of BASE, the branch treewide/entries below the pull
# request, in the current directory into TREE: base leaves it as it is;
# head fetches the commits of the pull request from series.bundle beside
# this script into the branch series, checks it out, and fails unless its
# head is HEAD.
set -o errexit -o nounset -o pipefail
here=$(dirname -- "$(readlink -f -- "$0")")
base=$(cat -- "$here/base.txt")
head=$(cat -- "$here/head.txt")
[[ $(git rev-parse HEAD) == "$base" ]]
case $1 in
base) ;;
head)
  git fetch --quiet "$here/series.bundle" "refs/heads/series1186:refs/heads/series"
  git checkout --quiet series
  [[ $(git rev-parse HEAD) == "$head" ]]
  ;;
*)
  printf 'unknown tree %s\n' "$1" >&2
  exit 1
  ;;
esac
git log -1 --format='tree %H %s'
