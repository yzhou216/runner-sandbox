#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds in mutopia/ the tree to engrave: collection-pages of
# MutopiaProject/MutopiaProject with 12 fix branches merged and the 8 piece
# commits of piece-tools picked on top, leaving out its first commit,
# ea39de738, whose .gitignore, README.rst, and flake/lilypond.nix conflict
# with collection-pages.  Every branch is pinned at the head it had when
# this session started, and the result must have the tree that the same
# merges gave with git merge-tree before the push.
set -euo pipefail

url=https://github.com/MutopiaProject/MutopiaProject
base=844f1415de0def6a73b5c3ebef94dfb843ca5a76
tree=ae97e4744028970064eb37c6a61c49db77f4560e

# Head and name of each merged branch, in the order of the merges
merges='
f2ae7a8edf9f71f38c2eaae1bd8748ada3849d73 treewide/hymn-layout-spacing
b6aac8e64580c103ad264b611483ccaf8bbc6467 treewide/unfold-repeats
19f1c9955420a37f23bef6d944dbec3c6ed3cf1b treewide/other-2
cea390b27854715291fb7baa642b9dc6627ac8c3 treewide/syntax
b0d8d7ae0556ee6991157132db4660d4df78466d treewide/other-1
0e40837db65783daa5fa6659522b26948551b1bb treewide/entries
2f23f60f643e7e1c62fd4eaea6c1b72873de7dfc treewide/pitch
c1293b0b52d27541faaad27cb90d9078afdfda3c treewide/convert-ly-gaps
012f45701395221c78032b2a8d6dbbba19ee372e treewide/sceaux-2.26
e5707c059887cd79f65027ddcf533a3f299fc2d2 treewide/guile
c19dd23ea251489069d381638cf350942c488080 treewide/auto-beam
81c30818e1a427af7d8a4fc2e155d7dba1f889e1 LullyJB/sceaux-2.26
'

# Head of piece-tools and the commit before its piece commits
picks_head=7fdf94ac2c8dbc262c8bbd9879a18efa6acb4ee6
picks_base=ea39de73826a3ca1283776ba40858b56a62d0052

git init --quiet mutopia
cd mutopia
git config user.name runner-sandbox
git config user.email runner-sandbox@localhost

refspecs=("$base:refs/heads/collection-pages" "$picks_head:refs/remotes/origin/piece-tools")
while read -r sha name; do
  [ -n "$sha" ] && refspecs+=("$sha:refs/remotes/origin/$name")
done <<<"$merges"
git fetch --quiet --no-tags "$url" "${refspecs[@]}"

git checkout --quiet collection-pages
while read -r sha name; do
  [ -n "$sha" ] && git merge --quiet --no-edit "origin/$name"
done <<<"$merges"
git cherry-pick "$picks_base..origin/piece-tools" >/dev/null

git log --format='%h %s' "$base..HEAD" --first-parent
got=$(git rev-parse 'HEAD^{tree}')
if [ "$got" != "$tree" ]; then
  echo "tree $got, expected $tree" >&2
  exit 1
fi
echo "tree $got as expected"
