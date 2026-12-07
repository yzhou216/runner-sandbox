#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Looks into how a cross-compiled Go from ./old (binary bootstrap) differs
# from the one from ./new (built from source): the build information and ELF
# notes of gofmt, the bytes that differ, and whether rebuilding the old one
# with --check gives the same output again.
#
# Usage: cross-diff.sh <attribute>
set -euo pipefail
attr=$1
mkdir -p logs

new=$(nix-build ./new -A "$attr" --no-out-link)
old=$(nix-build ./old -A "$attr" --no-out-link)
go=$(nix-build ./old -A go --no-out-link)/bin/go
readelf=$(nix-build ./old -A binutils-unwrapped --no-out-link)/bin/readelf

for t in old new; do
  bin=${!t}/share/go/bin/gofmt
  "$go" version -m "$bin" > "logs/cross-$t-buildinfo.txt"
  "$readelf" -n -S "$bin" > "logs/cross-$t-readelf.txt"
done
diff logs/cross-old-buildinfo.txt logs/cross-new-buildinfo.txt || true
diff logs/cross-old-readelf.txt logs/cross-new-readelf.txt || true
cmp -l "$old/share/go/bin/gofmt" "$new/share/go/bin/gofmt" > logs/cross-cmp.txt || true
echo "gofmt: $(wc -l < logs/cross-cmp.txt) bytes differ"
head -40 logs/cross-cmp.txt

# Exit status of nix-build, not of tee
for t in old new; do
  if nix-build "./$t" -A "$attr" --check -K 2>&1 | tee "logs/cross-$t-check.log" | tail -5; then
    echo "$attr from $t: rebuilt identically"
  else
    echo "$attr from $t: not reproducible"
    check=$(ls -d "${!t}.check" 2>/dev/null || true)
    if [ -n "$check" ]; then
      cmp -l "${!t}/share/go/bin/gofmt" "$check/share/go/bin/gofmt" > "logs/cross-$t-check-cmp.txt" || true
      echo "gofmt: $(wc -l < "logs/cross-$t-check-cmp.txt") bytes differ between two builds from $t"
    fi
  fi
done
