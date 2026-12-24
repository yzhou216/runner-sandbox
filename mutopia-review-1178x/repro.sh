#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: repro.sh OUT
#
# Run in the dev shell of a clone of the project.  Reproduces e84b64614
# from its parent: convert-ly --edit --to=2.26.0 of LilyPond 2.26.0 on
# tremolo.ily of KV447 from 2.13.9 and on defs.ily of KV495, then nix fmt
# on both, and writes the difference from the commit to OUT/e84.diff, the
# messages to OUT/e84.log, and what nix fmt changed to OUT/e84.fmt.diff.
set -o errexit -o nounset -o pipefail
out=$1
mkdir -p -- "$out"
c=e84b64614f3a51c54d3710523a1d5bbc390e4635
t=ftp/MozartWA/KV447/MozartHornConcerto3/MozartHornConcerto3-lys/tremolo.ily
d=ftp/MozartWA/KV495/MozartHornConcerto4/MozartHornConcerto4-lys/defs.ily
git checkout --quiet --force "$c^"
{
  lilypond --version | head -n 1
  convert-ly --version
  convert-ly --edit --from=2.13.9 --to=2.26.0 "$t" </dev/null
  convert-ly --edit --to=2.26.0 "$d" </dev/null
} >"$out/e84.log" 2>&1
rm --force -- "$t~" "$d~"
git diff >"$out/e84.convert.diff"
cp -- "$t" "$out/tremolo.converted.ily"
cp -- "$d" "$out/defs.converted.ily"
nix fmt -- "$t" "$d" >>"$out/e84.log" 2>&1
{
  diff --unified -- "$out/tremolo.converted.ily" "$t" || true
  diff --unified -- "$out/defs.converted.ily" "$d" || true
} >"$out/e84.fmt.diff"
git diff "$c" -- "$t" "$d" >"$out/e84.diff"
git checkout --quiet --force "$c"
