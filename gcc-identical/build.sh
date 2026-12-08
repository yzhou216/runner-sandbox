#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Instantiate haskell.compiler.ghc622Bootstrap of yzhou216/nixpkgs at one
# commit, find the derivations of GHC 6.2.2's stage1 compiler and its base and
# haskell98 libraries in the closure, build them with gcc as the chain's C
# compiler, and pack their outputs as a tarball that keeps the nix/store paths
# so that another job can compare them after normalising the hashes.
#   bash build.sh REV NAME
set -euo pipefail
rev=$1 name=$2
here=$(dirname "$(realpath "$0")")
out=$here/out
mkdir -p "$out"
log=$out/$name.log

nixpkgs=$RUNNER_TEMP/nixpkgs-$name
mkdir -p "$nixpkgs"
curl -fsSL "https://github.com/yzhou216/nixpkgs/archive/$rev.tar.gz" |
  tar -xz -C "$nixpkgs" --strip-components 1
echo "rev $rev" | tee "$log"
cd "$nixpkgs"

drv=$(nix-instantiate -A haskell.compiler.ghc622Bootstrap 2>> "$log")
echo "drv ghc622Bootstrap $drv" | tee -a "$log"
closure=$(nix-store -qR "$drv" | tee -a "$log")

drvs=()
paths=()
for pkg in base haskell98 stage1; do
  d=$(printf '%s\n' "$closure" | grep -E "/ghc-6\.2\.2-$pkg-6\.2\.2\.drv$") || {
    echo "no derivation of $pkg in the closure of $drv" | tee -a "$log" >&2
    exit 1
  }
  echo "drv $pkg $d" | tee -a "$log"
  drvs+=("$d")
done

time nix-store --realise "${drvs[@]}" 2>&1 | tee -a "$log"

for pkg in base haskell98 stage1; do
  d=$(printf '%s\n' "$closure" | grep -E "/ghc-6\.2\.2-$pkg-6\.2\.2\.drv$")
  for p in $(nix-store -q --outputs "$d"); do
    echo "out $pkg $p" | tee -a "$log"
    paths+=("${p#/}")
  done
done
[ "${#paths[@]}" -eq 3 ] || {
  echo "expected three outputs, got ${#paths[@]}" | tee -a "$log" >&2
  exit 1
}

tar -czf "$out/$name.tar.gz" -C / "${paths[@]}"
ls -l "$out" | tee -a "$log"
