#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds every attribute of localnet2/shard-<shard>.txt from the Nixpkgs commit
# REV.  VARIANT "master" applies nothing and "fixed" applies localnet2/fix.patch.
# Each package gets a dummy attribute so it is built here instead of substituted
# from the unsandboxed Hydra build.
#
# With CONCURRENT=1 the whole shard goes to a single nix-build call, which
# builds its attributes in parallel, as nixpkgs-review does when it reviews
# python313Packages and python314Packages together.  With CONCURRENT=0 (the
# default) each attribute is built on its own, so the log and the time belong
# to one attribute.  Writes results/<variant>-<shard>.tsv and one log per
# failure.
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

expr() {
  cat <<NIX
let
  p = import ./nixpkgs { };
in
p.$1.overrideAttrs { sandboxProbe = "localnet"; }
NIX
}

nixlist() {
  printf '[\n'
  while read -r attr; do
    [ -n "$attr" ] || continue
    printf '  ( %s )\n' "$(expr "$attr")"
  done <"$here/shard-$shard.txt"
  printf ']\n'
}

tsv=$out/$VARIANT-$shard.tsv
: >"$tsv"

if [ "${CONCURRENT:-0}" = 1 ]; then
  start=$(date +%s)
  log=$out/$VARIANT-$shard.log
  if nix-build --no-out-link --keep-going --timeout 3600 -E "$(nixlist)" >"$log" 2>&1; then
    status=ok
    rm "$log"
  else
    status=fail
  fi
  printf '%s\t%s\t%s\n' "$shard" "$status" "$(($(date +%s) - start))" | tee -a "$tsv"
  exit 0
fi

while read -r attr; do
  [ -n "$attr" ] || continue
  start=$(date +%s)
  log=$out/$VARIANT-$attr.log
  if nix-build --no-out-link --keep-going --timeout 3600 -E "$(expr "$attr")" >"$log" 2>&1; then
    status=ok
    rm "$log"
  else
    status=fail
  fi
  printf '%s\t%s\t%s\n' "$attr" "$status" "$(($(date +%s) - start))" | tee -a "$tsv"
done <"$here/shard-$shard.txt"
