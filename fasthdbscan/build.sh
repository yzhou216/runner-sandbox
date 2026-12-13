#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds every attribute of fasthdbscan/shard-<shard>.txt from the Nixpkgs commit
# REV.  VARIANT "fixed" applies fasthdbscan/fix.patch and "master" applies
# nothing.  Each package gets a dummy attribute so it is built here instead of
# substituted from the Hydra build.  The attribute android-sources stands for
# the Android SDK sources package of API 37.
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
esac

nix config show sandbox

expr() {
  if [ "$1" = android-sources ]; then
    cat <<NIX
let
  p = import ./nixpkgs {
    config = {
      allowUnfree = true;
      android_sdk.accept_license = true;
    };
  };
  sdk = p.androidenv.composeAndroidPackages {
    platformVersions = [ "37.0" ];
    includeSources = true;
    includeEmulator = false;
    includeSystemImages = false;
    includeNDK = false;
    buildToolsVersions = [ ];
  };
in
sdk.androidsdk.overrideAttrs { sandboxProbe = "fasthdbscan"; }
NIX
  else
    cat <<NIX
let
  p = import ./nixpkgs { };
in
p.$1.overrideAttrs { sandboxProbe = "fasthdbscan"; }
NIX
  fi
}

tsv=$out/$VARIANT-$shard.tsv
: >"$tsv"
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
