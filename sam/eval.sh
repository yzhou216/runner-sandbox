#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: sam/eval.sh baseline | sam/eval.sh <group>
# Runs the Nixpkgs CI evaluation on x86_64-linux and aarch64-darwin: the
# baseline at BASE, or BASE with the commits of one group cherry-picked,
# compared with the baseline in ./baseline.  The report goes to
# results/<group>.md.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source "$here/revs.sh"
group=$1
systems='["x86_64-linux" "aarch64-darwin"]'
git init -q nixpkgs
git -C nixpkgs fetch -q --depth 1 https://github.com/NixOS/nixpkgs "$BASE"
git -C nixpkgs checkout -q FETCH_HEAD
mkdir -p results
if [ "$group" = baseline ]; then
  nix-build nixpkgs/ci -A eval.baseline --arg evalSystems "$systems" --out-link baseline-link
  tar -chf baseline.tar -C baseline-link .
  exit 0
fi
git -C nixpkgs fetch -q https://github.com/yzhou216/nixpkgs structured-attrs-more
git -C nixpkgs -c user.name=ci -c user.email=ci@localhost cherry-pick ${GROUP[$group]}
git -C nixpkgs log --oneline -5
mkdir baseline && tar -xf baseline.tar -C baseline
baseline=$(nix-store --add baseline)
nix-build nixpkgs/ci -A eval.full --arg evalSystems "$systems" --arg baseline "$baseline" --out-link report
cp report/step-summary.md "results/$group.md"
cat "results/$group.md" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
cat "results/$group.md"
