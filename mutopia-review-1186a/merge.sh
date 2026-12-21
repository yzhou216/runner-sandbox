#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: merge.sh TREE
#
# Turns the checkout of master in the current directory into TREE: master
# leaves it as it is; merge applies the changes of the pull request, BASE
# to HEAD, which gives the tree of the merge of the pull request with
# master, and fails unless the tree is MERGE_TREE.
set -o errexit -o nounset -o pipefail
base=386c76044771c5c8642d664cef945aeff55a1fb1
head=c1293b0b52d27541faaad27cb90d9078afdfda3c
merge_tree=9c90c24c895983ce1f68c366ec0bbc9d09092bc3
git log -1 --format='checkout %H %s'
case $1 in
master) ;;
merge)
  git fetch --quiet --depth=1 origin "$base" "$head"
  git diff --binary "$base" "$head" | git apply --index --3way
  tree=$(git write-tree)
  printf 'tree %s\n' "$tree"
  [[ $tree == "$merge_tree" ]]
  ;;
*)
  printf 'unknown tree %s\n' "$1" >&2
  exit 1
  ;;
esac
