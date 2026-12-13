#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Counts the attributes whose output paths change with gradle/fix.patch, per
# system, with the evaluation of Nixpkgs CI (ci/eval) at REV with and without
# the patch.  Writes results/count-<system>.txt with one attribute path per
# line.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
mkdir -p results base fixed
for d in base fixed; do
  curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" |
    tar -xz --strip-components=1 -C "$d"
done
patch -d fixed -p1 <"$here/fix.patch"

for system in aarch64-darwin x86_64-linux; do
  for d in base fixed; do
    out=$(nix-build "$d/ci" -A eval.singleSystem --argstr evalSystem "$system" --no-out-link)
    cp "$out/$system/paths.json" "results/$d-$system.json"
  done
  nix run nixpkgs#jq -- -r -n \
    --slurpfile b "results/base-$system.json" --slurpfile f "results/fixed-$system.json" \
    '$b[0] as $b | $f[0] | to_entries[] | select($b[.key] != .value) | .key' |
    sort >"results/count-$system.txt"
  echo "$system: $(nix run nixpkgs#jq -- 'length' "results/base-$system.json") attrs, $(wc -l <"results/count-$system.txt") changed"
done
