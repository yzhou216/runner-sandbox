#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: repro.sh OUT
#
# Run in the dev shell at the root of a clone of the project.  Redoes the
# conversion of 14dd8e385 from its parent as its message describes it,
# runs nix fmt on the two files, and writes the difference from the
# commit to OUT/14dd8e385.diff.
set -o errexit -o nounset -o pipefail
out=$1
mkdir -p -- "$out"
c=14dd8e385a
git checkout --quiet --force "$c^"
t=ftp/MozartWA/KV447/MozartHornConcerto3/MozartHornConcerto3-lys/tremolo.ily
d=ftp/MozartWA/KV495/MozartHornConcerto4/MozartHornConcerto4-lys/defs.ily
{
  convert-ly --edit --from=2.13.9 "$t" </dev/null
  convert-ly --edit "$d" </dev/null
} >"$out/convert.log" 2>&1
rm --force -- "$t~" "$d~"
git diff >"$out/convert-only.diff"
nix fmt -- "$t" "$d" >>"$out/convert.log" 2>&1 || true
git diff "$c" -- "$t" "$d" >"$out/14dd8e385.diff" || true
git checkout --quiet --force "$c"
