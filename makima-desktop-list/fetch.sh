#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Clones makima at v0.10.3 into <source directory> and writes the diffs
# of the commits in `commits` against it, pr.diff, 67.diff, and 68.diff,
# into <diff directory>, as GitHub serves the .diff of a pull request.
#
# Usage: fetch.sh <source directory> <diff directory>
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
src=$(realpath -m "$1")
diffs=$(realpath -m "$2")
mkdir -p "$diffs"
read_value() { grep -v '^#' "$here/commits" | grep "^$1 " | cut -d' ' -f2; }
base=$(read_value base)

git clone --quiet https://github.com/cyber-sushi/makima "$src"
git -C "$src" fetch --quiet https://github.com/yzhou216/makima \
  "$(read_value pr)" "$(read_value 67)" "$(read_value 68)"
git -C "$src" checkout --quiet "$base"
for d in pr 67 68; do
  git -C "$src" diff "$base" "$(read_value "$d")" >"$diffs/$d.diff"
done
