#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Instantiates the riscv64-linux checks of the flake FLAKE, writes their
# build closure to $RUNNER_TEMP/closure.txt for the drv milestones of
# mp/build.sh, and prints how many derivations are left to build and fetch.
set -euo pipefail

checks=(lilypond lint-commits manual treefmt)
for c in "${checks[@]}"; do
  nix eval --raw "$FLAKE#checks.riscv64-linux.$c.drvPath"
  echo
done > "$RUNNER_TEMP/checks.txt"
cat "$RUNNER_TEMP/checks.txt"
xargs nix-store -qR < "$RUNNER_TEMP/checks.txt" | grep '\.drv$' | sort -u > "$RUNNER_TEMP/closure.txt"
echo "$(wc -l < "$RUNNER_TEMP/closure.txt") derivations in the build closure"
sed 's/$/^*/' "$RUNNER_TEMP/checks.txt" | xargs nix build --dry-run 2> "$RUNNER_TEMP/plan.txt" ||
  { cat "$RUNNER_TEMP/plan.txt"; exit 1; }
grep 'will be' "$RUNNER_TEMP/plan.txt" || echo "nothing left to build"
