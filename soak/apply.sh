#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Adds the load generator and the server diagnostics to a snapshot, the same
# way for every snapshot:
#
#   soak/apply.sh snapshots/<name>
#
# It copies soak/loadgen/ to <snapshot>/loadgen/ and adds it to the workspace
# members, copies soak/diag/soak.rs to <snapshot>/server/src/soak.rs, and adds
# `mod soak;` and `.add_plugins(soak::SoakPlugin)` to the server's main.rs.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
snapshot=${1:?usage: soak/apply.sh <snapshot directory>}
main=$snapshot/server/src/main.rs

rm -rf "$snapshot/loadgen"
cp -r "$here/loadgen" "$snapshot/loadgen"
cp "$here/diag/soak.rs" "$snapshot/server/src/soak.rs"

if ! grep -q '"loadgen"' "$snapshot/Cargo.toml"; then
  sed -i -E 's/^members = \[(.*)\]/members = [\1, "loadgen"]/' "$snapshot/Cargo.toml"
fi
if ! grep -q '^mod soak;' "$main"; then
  sed -i '0,/^use /s//mod soak;\n&/' "$main"
fi
if ! grep -q 'soak::SoakPlugin' "$main"; then
  sed -i -E 's/^(\s*)\.run\(\);/\1.add_plugins(soak::SoakPlugin)\n\1.run();/' "$main"
fi

# Fail unless each change landed exactly once
check() {
  local count
  count=$(grep -c -- "$1" "$2" || true)
  if [ "$count" -ne 1 ]; then
    echo "apply.sh: expected one '$1' in $2, found $count" >&2
    exit 1
  fi
}
check '"loadgen"' "$snapshot/Cargo.toml"
check '^mod soak;' "$main"
check 'soak::SoakPlugin' "$main"
grep -n 'members' "$snapshot/Cargo.toml"
grep -n -e '^mod soak;' -e 'soak::SoakPlugin' "$main"
