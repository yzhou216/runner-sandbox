#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds geoclue2, and geoclue2-with-demo-agent where it is not marked
# broken, from nixpkgs at NIXPKGS_REV with the patch named by the first
# argument, on the platform of the runner, and records their closures.
# Results go to results/platform.
set -euo pipefail

variant=$1
here=$(cd "$(dirname "$0")" && pwd)
out=$PWD/results/platform
mkdir -p "$out"
status=0

git init -q nixpkgs
git -C nixpkgs fetch -q --depth 1 https://github.com/NixOS/nixpkgs "$NIXPKGS_REV"
git -C nixpkgs -c advice.detachedHead=false checkout -q FETCH_HEAD
git -C nixpkgs apply "$here/patches/$variant.patch"

system=$(nix eval --impure --raw --expr builtins.currentSystem)
echo "$system" | tee "$out/system"
for attr in geoclue2 geoclue2-with-demo-agent; do
  if [ "$(nix eval --impure --expr "(import ./nixpkgs { }).$attr.meta.broken or false")" = true ]; then
    echo "$attr: marked broken on $system, skipped" | tee -a "$out/summary.txt"
    continue
  fi
  if p=$(nix build -L --impure --no-link --print-out-paths --expr "(import ./nixpkgs { }).$attr.out" 2>"$out/$attr.log"); then
    nix path-info -rS "$p" >"$out/$attr.closure"
    echo "$attr: $p, $(wc -l <"$out/$attr.closure") paths, closure $(nix path-info -S "$p" | awk '{print $2}') bytes" |
      tee -a "$out/summary.txt"
    if grep -qE -- '-gtk\+3-' "$out/$attr.closure"; then
      echo "  gtk3 in closure" | tee -a "$out/summary.txt"
      status=1
    else
      echo "  no gtk3" | tee -a "$out/summary.txt"
    fi
    find "$p" -type f -perm -u+x | sort >>"$out/$attr.programs"
  else
    echo "$attr: failed to build" | tee -a "$out/summary.txt"
    tail -n 40 "$out/$attr.log"
    status=1
  fi
done
exit "$status"
