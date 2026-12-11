#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds every attribute of localnet/shard-<shard>.txt from the Nixpkgs commit
# REV, with localnet/fix.patch applied when VARIANT is "fixed".  Each package
# gets a dummy attribute so it is built here instead of substituted from the
# unsandboxed Hydra build.  Writes results/<variant>-<shard>.tsv and one log
# per failure.
set -euo pipefail

shard=$1
here=$(cd "$(dirname "$0")" && pwd)
out=$PWD/results
mkdir -p "$out" nixpkgs

curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" |
  tar -xz --strip-components=1 -C nixpkgs
if [ "$VARIANT" = fixed ]; then
  patch -d nixpkgs -p1 <"$here/fix.patch"
fi

nix config show sandbox

tsv=$out/$VARIANT-$shard.tsv
: >"$tsv"
while read -r attr; do
  [ -n "$attr" ] || continue
  start=$(date +%s)
  log=$out/$VARIANT-$attr.log
  if nix-build --no-out-link --keep-going --timeout 3600 -E "
    let p = import ./nixpkgs { }; in
    p.$attr.overrideAttrs { sandboxProbe = \"localnet\"; }
  " >"$log" 2>&1; then
    status=ok
    rm "$log"
  else
    status=fail
    drv=$(nix-instantiate -E "
      let p = import ./nixpkgs { }; in
      p.$attr.overrideAttrs { sandboxProbe = \"localnet\"; }
    " 2>/dev/null || true)
    [ -n "$drv" ] && nix log "$drv" >"$log.build" 2>/dev/null || true
  fi
  printf '%s\t%s\t%s\n' "$attr" "$status" "$(($(date +%s) - start))" | tee -a "$tsv"
done <"$here/shard-$shard.txt"
