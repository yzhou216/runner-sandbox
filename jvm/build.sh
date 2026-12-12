#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds every attribute of jvm/shard-<shard>.txt from the Nixpkgs commit
# REV.  VARIANT "fixed" applies jvm/fix.patch, "sysapp" applies
# jvm/sysapp.patch, and "master" applies nothing.  Each package gets a

# unsandboxed Hydra build, and the flaky timing test of
# 
# Writes results/<variant>-<shard>.tsv and one log per failure.
set -euo pipefail

shard=$1
here=$(cd "$(dirname "$0")" && pwd)
out=$PWD/results
mkdir -p "$out" nixpkgs

curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" |
  tar -xz --strip-components=1 -C nixpkgs
case $VARIANT in
  fixed) patch -d nixpkgs -p1 <"$here/fix.patch" ;;
  sysapp) patch -d nixpkgs -p1 <"$here/sysapp.patch" ;;
esac

nix config show sandbox

# Shard lines are "tag<TAB>attr<TAB>nix attrset merged into overrideAttrs".
expr() {
  cat <<NIX
let
  p = import ./nixpkgs { };
in
p.$1.overrideAttrs (o: { sandboxProbe = "jvm"; } // ($2))
NIX
}

tsv=$out/$VARIANT-$shard.tsv
: >"$tsv"
while IFS=$'\t' read -r tag attr extra; do
  [ -n "$tag" ] || continue
  extra=${extra:-"{ }"}
  start=$(date +%s)
  log=$out/$VARIANT-$tag.log
  if nix-build --no-out-link --keep-going --timeout 3600 -E "$(expr "$attr" "$extra")" >"$log" 2>&1; then
    status=ok
    rm "$log"
  else
    status=fail
  fi
  printf '%s\t%s\t%s\n' "$tag" "$status" "$(($(date +%s) - start))" | tee -a "$tsv"
done <"$here/shard-$shard.txt"
