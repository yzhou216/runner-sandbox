#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds every attribute of hydracxx/shard-<shard>.txt from the Nixpkgs commit
# REV.  VARIANT names hydracxx/<variant>.patch, applied before building;
# "master" applies nothing.  Each package gets a dummy attribute so it is built
# here instead of substituted from Hydra.  Writes results/<variant>-<shard>.tsv
# and one log per failure.
set -euo pipefail

shard=$1
here=$(cd "$(dirname "$0")" && pwd)
out=$PWD/results
mkdir -p "$out"
work=nixpkgs-$VARIANT
mkdir -p "$work"

curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" |
  tar -xz --strip-components=1 -C "$work"
[ "$VARIANT" = master ] || patch -d "$work" -p1 <"$here/$VARIANT.patch"

nix config show sandbox

tsv=$out/$VARIANT-$shard.tsv
: >"$tsv"
while read -r attr; do
  [ -n "$attr" ] || continue
  start=$(date +%s)
  log=$out/$VARIANT-$attr.log
  if nix-build --no-out-link --keep-going --timeout 3600 \
    -E "(import ./$work { }).$attr.overrideAttrs { sandboxProbe = \"hydracxx\"; }" >"$log" 2>&1; then
    status=ok
    rm "$log"
  else
    status=fail
  fi
  printf '%s\t%s\t%s\n' "$attr" "$status" "$(($(date +%s) - start))" | tee -a "$tsv"
done <"$here/shard-$shard.txt"
