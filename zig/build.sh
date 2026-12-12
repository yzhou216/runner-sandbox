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
# results/<variant>-<shard>.tsv and one log per entry.
#
# The fix patches Zig on Darwin, so "fixed" builds Zig here.  The stage 3
# build of Zig 0.15 and later declares an upper bound of 7.8 to 9.6 GB of
# memory, more than the 7 GB of a standard arm64 macOS runner, and refuses to
# start, so the overlay raises the build runner's limit with --maxrss.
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

pkgs='(import ./nixpkgs {
  overlays = [
    (f: p: p.lib.genAttrs [ "zig_0_15" "zig_0_16" "zig_0_17" ] (n:
      p.${n}.overrideAttrs (o: {
        cmakeFlags = o.cmakeFlags ++ [ "-DZIG_EXTRA_BUILD_ARGS=--maxrss;16000000000" ];
      })))
  ];
})'
[ "$VARIANT" = fixed ] || pkgs='(import ./nixpkgs { })'

tsv=$out/$VARIANT-$shard.tsv
: >"$tsv"
while read -r kind attr; do
  [ -n "$attr" ] || continue
  start=$(date +%s)
  log=$out/$VARIANT-$kind-$attr.log
  if case $kind in
    deps)
      drv=$(nix-instantiate -E "$pkgs.$attr.zigDeps") &&
        echo "$drv" &&
        nix-store -r "$drv" &&
        nix-store -r --check "$drv"
      ;;
    pkg)
      nix-build --no-out-link --keep-going --timeout 7200 \
        -E "$pkgs.$attr.overrideAttrs { sandboxProbe = \"zig\"; }"
      ;;
  esac >"$log" 2>&1; then
    status=ok
  else
    status=fail
  fi
  printf '%s\t%s\t%s\t%s\n' "$kind" "$attr" "$status" "$(($(date +%s) - start))" | tee -a "$tsv"
done <"$here/shard-$shard.txt"
