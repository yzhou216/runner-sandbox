#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Evaluates the output paths of nixpkgs for the system in the first
# argument at NIXPKGS_REV and at the commit of the fork in the second
# argument, the way .github/workflows/eval.yml of nixpkgs does, and diffs
# them with eval.diff.  The diff goes to diff/, laid out as the eval
# workflow uploads it, for eval.combine and eval.compare.
set -euo pipefail

system=$1
rev=$2

git init -q base
git -C base fetch -q --depth 1 https://github.com/NixOS/nixpkgs "$NIXPKGS_REV"
git -C base fetch -q --depth 2 https://github.com/yzhou216/nixpkgs "$rev"
test "$(git -C base rev-parse "$rev^")" = "$NIXPKGS_REV"
git -C base -c advice.detachedHead=false checkout -q "$NIXPKGS_REV"
git -C base worktree add -q --detach "$PWD/merged" "$rev"
git -C merged diff "$NIXPKGS_REV" HEAD

eval_tree() { # tree, out link
  nix-build "$1/ci" -A eval.singleSystem \
    --argstr evalSystem "$system" \
    --arg chunkSize 8000 \
    --out-link "$2"
}

time eval_tree base target
time eval_tree merged merged-out
nix-build merged/ci -A eval.diff \
  --arg beforeDir ./target \
  --arg afterDir ./merged-out \
  --argstr evalSystem "$system" \
  --out-link diff-link
mkdir -p diff
cp -rL diff-link/. diff/
jq '{rebuilds: (.rebuilds | length), changed: (.changed | length), added: (.added | length), removed: (.removed | length)}' \
  "diff/$system/diff.json"
