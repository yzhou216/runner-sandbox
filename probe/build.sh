#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds every attribute of probe/shard-<shard>.txt from the Nixpkgs commit
# REV.  VARIANT "fixed" applies probe/fix.patch and "master" applies nothing.
# Each package gets a dummy attribute so it is built here instead of
# substituted from the unsandboxed Hydra build.  Attributes still queued after
# BUDGET seconds are recorded as skipped.  Writes results/<variant>-<shard>.tsv
# and one log per failure.
set -euo pipefail

shard=$1
here=$(cd "$(dirname "$0")" && pwd)
out=$PWD/results
budget=${BUDGET:-18000}
mkdir -p "$out" nixpkgs

curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" |
  tar -xz --strip-components=1 -C nixpkgs
case $VARIANT in
  fixed) patch -d nixpkgs -p1 <"$here/fix.patch" ;;
esac

nix config show sandbox

expr() {
  cat <<NIX
let p = import ./nixpkgs { }; in
p.$1.overrideAttrs { sandboxProbe = "localnet"; }
NIX
}

tsv=$out/$VARIANT-$shard.tsv
: >"$tsv"
t0=$(date +%s)
while read -r attr; do
  [ -n "$attr" ] || continue
  if [ $(($(date +%s) - t0)) -gt "$budget" ]; then
    printf '%s\tskipped\t0\n' "$attr" | tee -a "$tsv"
    continue
  fi
  start=$(date +%s)
  log=$out/$VARIANT-$attr.log
  if nix-build --no-out-link --keep-going --timeout 1800 -E "$(expr "$attr")" >"$log" 2>&1; then
    status=ok
    rm "$log"
  else
    status=fail
  fi
  printf '%s\t%s\t%s\n' "$attr" "$status" "$(($(date +%s) - start))" | tee -a "$tsv"
done <"$here/shard-$shard.txt"
