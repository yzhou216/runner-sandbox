#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Checks every line of zig/shard-<shard>.txt against the Nixpkgs commit REV,
# with zig/fix.patch applied when VARIANT is "fixed".  A line "deps <attr>"
# substitutes the fixed-output derivation <attr>.zigDeps and then rebuilds it
# with --check, so the fetch runs here under the configured sandbox mode and
# its output is compared with Hydra's.  A line "pkg <attr>" builds <attr> with
# a dummy attribute so it is built here instead of substituted.  Writes
# results/<variant>-<shard>.tsv and one log per failure.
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
while read -r kind attr; do
  [ -n "$attr" ] || continue
  start=$(date +%s)
  log=$out/$VARIANT-$kind-$attr.log
  if case $kind in
    deps)
      drv=$(nix-instantiate -E "(import ./nixpkgs { }).$attr.zigDeps") &&
        echo "$drv" &&
        nix-store -r "$drv" &&
        nix-store -r --check "$drv"
      ;;
    pkg)
      nix-build --no-out-link --keep-going --timeout 7200 \
        -E "(import ./nixpkgs { }).$attr.overrideAttrs { sandboxProbe = \"zig\"; }"
      ;;
  esac >"$log" 2>&1; then
    status=ok
    rm "$log"
  else
    status=fail
  fi
  printf '%s\t%s\t%s\t%s\n' "$kind" "$attr" "$status" "$(($(date +%s) - start))" | tee -a "$tsv"
done <"$here/shard-$shard.txt"
