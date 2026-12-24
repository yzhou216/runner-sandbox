#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: repro-fdec.sh OUT COMMIT
#
# Run in the dev shell of a clone of the project.  Converts the two files
# that COMMIT changes from its parent with convert-ly 2.26.0, tremolo.ily
# from 2.13.9 as its message says and defs.ily from its own version,
# formats them with nix fmt, and writes the difference from COMMIT.
set -o errexit -o nounset -o pipefail
out=$1 c=$2
mkdir -p -- "$out"
t=ftp/MozartWA/KV447/MozartHornConcerto3/MozartHornConcerto3-lys/tremolo.ily
d=ftp/MozartWA/KV495/MozartHornConcerto4/MozartHornConcerto4-lys/defs.ily
git checkout --quiet --force "$c^"
{
  convert-ly --edit --from=2.13.9 --to=2.26.0 "$t" </dev/null
  convert-ly --edit --to=2.26.0 "$d" </dev/null
} >"$out/convert.log" 2>&1 || echo "convert-ly failed" >>"$out/convert.log"
rm --force -- "$t~" "$d~"
git diff >"$out/convert-only.diff" || true
nix fmt -- "$t" "$d" >>"$out/convert.log" 2>&1 || true
git diff "$c" -- "$t" "$d" >"$out/vs-commit.diff" || true
git checkout --quiet --force "$c"
