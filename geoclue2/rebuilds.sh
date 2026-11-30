#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Evaluates the output paths of nixpkgs at NIXPKGS_REV for the system in
# the first argument, as it is and with each patch in patches/, the way
# .github/workflows/eval.yml of nixpkgs does, and diffs each variant
# against the base with eval.diff.  The diffs go to diff/<variant>, laid
# out as the eval workflow uploads them, for eval.combine and
# eval.compare.
set -euo pipefail

system=$1
here=$(cd "$(dirname "$0")" && pwd)

git init -q base
git -C base fetch -q --depth 1 https://github.com/NixOS/nixpkgs "$NIXPKGS_REV"
git -C base -c advice.detachedHead=false checkout -q FETCH_HEAD

eval_tree() { # tree, out link
  nix-build "$1/ci" -A eval.singleSystem \
    --argstr evalSystem "$system" \
    --arg chunkSize 8000 \
    --out-link "$2"
}

time eval_tree base target
for patch in "$here"/patches/*.patch; do
  variant=$(basename "$patch" .patch)
  git -C base worktree add -q --detach "$PWD/$variant" HEAD
  git -C "$variant" apply "$patch"
  time eval_tree "$variant" "merged-$variant"
  nix-build "$variant/ci" -A eval.diff \
    --arg beforeDir ./target \
    --arg afterDir "./merged-$variant" \
    --argstr evalSystem "$system" \
    --out-link "diff-link-$variant"
  mkdir -p "diff/$variant"
  cp -rL "diff-link-$variant"/. "diff/$variant/"
  jq '{rebuilds: (.rebuilds | length), changed: (.changed | length), added: (.added | length), removed: (.removed | length)}' \
    "diff/$variant/$system/diff.json"
done
