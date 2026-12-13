#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds every attribute of sbwire/shard-<shard>.txt from the Nixpkgs commit
# REV.  VARIANT "fixed" applies sbwire/fix.patch and "master" applies nothing.
# Each package gets a dummy attribute so it is built here instead of
# substituted from the unsandboxed Hydra build.  A line starting with "file:"
# names a Nix file in sbwire/ that is called with the Nixpkgs set.  Writes
# results/<variant>-<shard>.tsv and one log per failure.
set -euo pipefail

shard=$1
here=$(cd "$(dirname "$0")" && pwd)
out=$PWD/results
mkdir -p "$out" nixpkgs

curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" |
  tar -xz --strip-components=1 -C nixpkgs
case $VARIANT in
  fixed) patch -d nixpkgs -p1 <"$here/fix.patch" ;;
esac

nix config show sandbox
nix config show allowed-impure-host-deps

expr() {
  case $1 in
    file:*) echo "import $here/${1#file:} (import ./nixpkgs { })" ;;
    *) echo "(import ./nixpkgs { }).$1.overrideAttrs { sandboxProbe = \"sbwire\"; }" ;;
  esac
}

tsv=$out/$VARIANT-$shard.tsv
: >"$tsv"
while read -r attr; do
  [ -n "$attr" ] || continue
  start=$(date +%s)
  log=$out/$VARIANT-${attr//[:\/]/_}.log
  if nix-build --no-out-link --keep-going --timeout 3600 -E "$(expr "$attr")" >"$log" 2>&1; then
    status=ok
    rm "$log"
  else
    status=fail
  fi
  printf '%s\t%s\t%s\n' "$attr" "$status" "$(($(date +%s) - start))" | tee -a "$tsv"
done <"$here/shard-$shard.txt"
