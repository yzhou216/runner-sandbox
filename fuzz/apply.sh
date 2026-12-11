#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Add the fuzz harness to a snapshot of the course project as the ignored test
# module server/src/tests/fuzz.rs.  Running it twice is harmless.

set -euo pipefail

dir=${1:?usage: fuzz/apply.sh <snapshot directory>}
here=$(cd "$(dirname "$0")" && pwd)
src=$dir/server/src

if [ -f "$src/tests.rs" ]; then
  root=$src/tests.rs
elif [ -f "$src/tests/mod.rs" ]; then
  root=$src/tests/mod.rs
else
  echo "no tests.rs or tests/mod.rs in $src" >&2
  exit 1
fi

mkdir -p "$src/tests"
cp "$here/fuzz.rs" "$src/tests/fuzz.rs"
grep -qx 'mod fuzz;' "$root" || printf '\nmod fuzz;\n' >> "$root"
echo "added $src/tests/fuzz.rs and 'mod fuzz;' in $root"
