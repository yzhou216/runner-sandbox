#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Instantiate haskell.compiler.ghc622Bootstrap of yzhou216/nixpkgs at one
# commit, find the derivations of GHC 6.2.2's stage1 compiler and its base and
# haskell98 libraries in the closure, build them with gcc as the chain's C
# compiler, and pack each one's output as a tarball that keeps its nix/store
# path, so that another job can compare them after normalising the hashes.
# Packing after each build keeps the earlier tarballs when a later one fails.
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
nix-store -qR "$drv" > "$out/$name.closure"
echo "closure $(wc -l < "$out/$name.closure") store paths" | tee -a "$log"

for pkg in stage1 base haskell98; do
  d=$(grep -E "ghc-6\.2\.2-$pkg-6\.2\.2\.drv$" "$out/$name.closure") || {
    echo "no derivation of $pkg in the closure of $drv" | tee -a "$log" >&2
    exit 1
  }
  echo "drv $pkg $d" | tee -a "$log"
  time nix-store --realise "$d" 2>&1 | tee -a "$log"

  mapfile -t paths < <(nix-store -q --outputs "$d")
  [ "${#paths[@]}" -eq 1 ] || {
    echo "expected one output of $d, got ${#paths[@]}" | tee -a "$log" >&2
    exit 1
  }
  echo "out $pkg ${paths[0]}" | tee -a "$log"
  tar -czf "$out/$name-$pkg.tar.gz" -C / "${paths[0]#/}"
done

ls -l "$out" | tee -a "$log"
