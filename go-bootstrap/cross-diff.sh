#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Looks into how a cross-compiled Go from ./old (binary bootstrap) differs
# from the one from ./new (built from source).  Run 47935061510 showed that
# each rebuilds identically with --check and that their stripped gofmt
# differs only in the content ID of its Go build ID, which the linker hashes
# before stripping.  This builds both without stripping and compares the
# sections and the DWARF producers of gofmt.
#
# Usage: cross-diff.sh <attribute>
set -euo pipefail
attr=$1
mkdir -p logs

readelf=$(nix-build ./old -A binutils-unwrapped --no-out-link)/bin/readelf

for t in old new; do
  out=$(nix-build --no-out-link -E \
    "(import ./$t { }).$attr.overrideAttrs { dontStrip = true; }" 2>&1 |
    tee "logs/cross-$t-unstripped.log" | tail -1)
  echo "$t unstripped: $out"
  bin=$out/share/go/bin/gofmt
  "$readelf" -S -W "$bin" | sed -E 's/^ *\[ *[0-9]+\] *//' > "logs/cross-$t-sections.txt"
  "$readelf" -z --debug-dump=info "$bin" 2> /dev/null |
    grep -A1 DW_AT_producer > "logs/cross-$t-producers.txt" || true
  "$readelf" -z -p .debug_str "$bin" > "logs/cross-$t-debug_str.txt" 2> /dev/null || true
  declare "$t=$bin"
done

cmp -l "$old" "$new" > logs/cross-unstripped-cmp.txt || true
echo "unstripped gofmt: $(wc -l < logs/cross-unstripped-cmp.txt) bytes differ"
diff logs/cross-old-sections.txt logs/cross-new-sections.txt || true
diff logs/cross-old-producers.txt logs/cross-new-producers.txt | head -40 || true
diff logs/cross-old-debug_str.txt logs/cross-new-debug_str.txt | head -40 || true
grep -o 'frandom-seed=[^ ]*' logs/cross-old-producers.txt logs/cross-new-producers.txt | sort -u || true
