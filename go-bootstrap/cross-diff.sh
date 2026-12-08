#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Looks into how a cross-compiled Go from ./old (binary bootstrap) differs
# from the one from ./new (built from source).
#
# Run 47935061510: each rebuilds identically with --check, and their gofmt
# differs only in the content ID of its Go build ID.  Run 47939529779: the
# same holds without stripping (gofmt has no DWARF) and with the same gcc
# random seed.  The content ID is the hash of the file as the external
# linker wrote it, and stdenv adds -rpath $out/lib to NIX_LDFLAGS, which
# patchelf --shrink-rpath later removes.  This shows the RUNPATH before
# patchelf, then builds both with NIX_NO_SELF_RPATH=1 and compares them.
#
# Usage: cross-diff.sh <attribute>
set -euo pipefail
attr=$1
mkdir -p logs

readelf=$(nix-build ./old -A binutils-unwrapped --no-out-link)/bin/readelf

build() {
  local tree=$1 override=$2 log=$3
  nix-build --no-out-link -E "(import ./$tree { }).$attr.overrideAttrs ($override)" 2>&1 |
    tee "logs/$log.log" | tail -1
}

out=$(build new '{ dontPatchELF = true; }' cross-new-unpatched)
echo "new without patchelf: $out"
"$readelf" -d "$out/share/go/bin/gofmt" | tee logs/cross-new-unpatched-dynamic.txt

for t in old new; do
  out=$(build "$t" 'old: { env = old.env // { NIX_NO_SELF_RPATH = "1"; }; }' "cross-$t-no-self-rpath")
  echo "$t with NIX_NO_SELF_RPATH=1: $out"
  declare "$t=$out"
done
diff -r --no-dereference "$old" "$new" > logs/cross-no-self-rpath-diff.txt || true
echo "NIX_NO_SELF_RPATH=1: $(wc -l < logs/cross-no-self-rpath-diff.txt) lines of diff -r"
head -20 logs/cross-no-self-rpath-diff.txt
nix store make-content-addressed --json "$old" "$new" > logs/cross-no-self-rpath-ca.json
ca_old=$(jq -r --arg p "$old" '.rewrites[$p]' logs/cross-no-self-rpath-ca.json)
ca_new=$(jq -r --arg p "$new" '.rewrites[$p]' logs/cross-no-self-rpath-ca.json)
echo "NIX_NO_SELF_RPATH=1: content-addressed old $ca_old, new $ca_new"
if [ "$ca_old" = "$ca_new" ]; then
  echo "NIX_NO_SELF_RPATH=1: identical apart from the store path"
else
  echo "NIX_NO_SELF_RPATH=1: outputs differ"
  exit 1
fi
