#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Checks the dependency health of the workspace in the current directory:
# RustSec advisories, cargo-deny, outdated and unused dependencies, and
# duplicate versions.  Each tool writes to $OUT, and a failing tool is logged
# in $OUT/status.txt without stopping the others.
set -uo pipefail
out=${OUT:?}
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"

step() { # name command...
  local name=$1
  shift
  timeout 900 "$@" > "$out/$name.txt" 2>&1
  echo "$name: exit $?" | tee -a "$out/status.txt"
}

step versions-tools bash -c 'cargo -V; cargo audit --version; cargo deny --version;
  cargo outdated --version; cargo upgrade --version; cargo machete --version'
step audit cargo audit
cargo audit --json > "$out/audit.json" 2> "$out/audit-json.err"
cp "$here/deny.toml" deny.toml
step deny cargo deny --all-features check advisories bans licenses sources
step outdated cargo outdated --workspace --root-deps-only
step outdated-all cargo outdated --workspace --depth 1
step upgrade cargo upgrade --dry-run --incompatible allow --pinned allow --verbose
step machete cargo machete
step machete-metadata cargo machete --with-metadata
step tree-d cargo tree --workspace -d --target all
step tree-d-native cargo tree --workspace -d -e normal
step tree-d-wasm cargo tree --workspace -d -e normal --target wasm32-unknown-unknown
step tree-d-names cargo tree --workspace -d -e normal --target all --depth 0 --prefix none
step versions python3 -I "$here/versions.py" Cargo.lock

# Which workspace dependencies pull in each crate with an advisory
python3 -I -c 'import json, sys
report = json.load(open(sys.argv[1]))
found = [v["package"] for v in report["vulnerabilities"]["list"]]
found += [w["package"] for kind in report.get("warnings", {}).values() for w in kind]
print("\n".join(sorted({p["name"] + "@" + p["version"] for p in found})))' \
  "$out/audit.json" > "$out/advisory-crates.txt" || echo "advisory-crates: failed" >> "$out/status.txt"
while read -r spec; do
  for target in all wasm32-unknown-unknown x86_64-unknown-linux-gnu; do
    printf '== %s, target %s\n' "$spec" "$target"
    cargo tree --workspace -e normal,build --target "$target" -i "$spec" --depth 3 2>&1 | head -n 40
  done
done < "$out/advisory-crates.txt" > "$out/advisory-paths.txt"

# Crates with more than one distinct version in the build of each platform
for target in x86_64-unknown-linux-gnu wasm32-unknown-unknown all; do
  printf '== target %s\n' "$target"
  cargo tree --workspace -e normal,build --target "$target" --prefix none --format '{p}' |
    awk '{print $1, $2}' | sort -u | awk '{n[$1]++; v[$1] = v[$1] " " $2}
      END {for (c in n) if (n[c] > 1) print c ":" v[c]}' | sort
done > "$out/duplicates.txt" 2>&1
