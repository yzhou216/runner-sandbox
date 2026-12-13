#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Counts the top-level attributes whose derivation changes with
# gradle/fix.patch, per system, by evaluating Nixpkgs at REV with and without
# the patch.  Writes results/count-<system>.txt with one attribute per line.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
mkdir -p results base fixed
for d in base fixed; do
  curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" |
    tar -xz --strip-components=1 -C "$d"
done
patch -d fixed -p1 <"$here/fix.patch"

for system in aarch64-darwin x86_64-darwin x86_64-linux aarch64-linux; do
  for d in base fixed; do
    nix-env -f "$d" -qaP --drv-path --argstr system "$system" \
      --arg config '{ allowUnfree = true; allowBroken = true; allowUnsupportedSystem = true; allowInsecure = true; permittedInsecurePackages = []; }' \
      2>"results/$d-$system.err" | sort >"results/$d-$system.txt" || head -5 "results/$d-$system.err"
  done
  diff "results/base-$system.txt" "results/fixed-$system.txt" | sed -n 's/^> *\([^ ]*\) .*/\1/p' |
    sort >"results/count-$system.txt" || true
  echo "$system: $(wc -l <"results/base-$system.txt") attrs, $(wc -l <"results/count-$system.txt") changed"
done
