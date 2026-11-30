#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs disko-install of disko at DISKO_REV, as it is and with fix.patch,
# in dry-run mode under Nix and Lix of Nixpkgs at NIXPKGS_REV, on a
# fresh git flake without nixosConfigurations each time.  Past
# getFlake, disko-install fails on the missing attribute; before it, it
# fails on the missing source path.

set -euo pipefail

here=$(dirname "$(readlink -f "$0")")
work=$RUNNER_TEMP/disko-fix
mkdir -p "$work"

git clone -q https://github.com/nix-community/disko "$work/stock"
git -C "$work/stock" checkout -q "${DISKO_REV:?}"
cp -r "$work/stock" "$work/fixed"
git -C "$work/fixed" apply "$here/fix.patch"

fails=0
n=0
for impl in nix lix; do
  bin=$(nix build --no-link --print-out-paths "github:NixOS/nixpkgs/${NIXPKGS_REV:?}#$impl^out")/bin
  for disko in stock fixed; do
    n=$((n + 1))
    flake=$work/flake-$n
    mkdir -p "$flake"
    git -C "$flake" init -q
    printf '{ outputs = _: { answer = "%s"; }; }\n' "$impl-$disko-$(date +%s%N)" >"$flake/flake.nix"
    git -C "$flake" add flake.nix
    git -C "$flake" -c user.name=probe -c user.email=probe@localhost commit -qm probe
    echo "== $impl ($("$bin/nix" --version)), disko $disko"
    log=$work/$impl-$disko.log
    PATH=$bin:$PATH bash "$work/$disko/disko-install" --dry-run \
      --flake "$flake#x" --disk main /dev/null >"$log" 2>&1 || true
    tail -n 6 "$log"
    if grep -q "attribute 'nixosConfigurations' missing" "$log"; then
      echo "RESULT $impl $disko: past getFlake"
    elif grep -q 'opening file' "$log"; then
      echo "RESULT $impl $disko: source path missing"
      fails=$((fails + 1))
    else
      echo "RESULT $impl $disko: other"
      fails=$((fails + 1))
    fi
  done
done
echo "$fails of $n combinations did not get past getFlake"
