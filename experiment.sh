#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Flake checks of the Mutopia Project with the commits in patches/ applied,
# the last of which writes header fields that are markups as text.  Run from
# the root of the sandbox, with the project in mutopia/.
set -o nounset -o pipefail
root=$PWD
out=$root/out
mkdir -p "$out"
git -C mutopia -c user.name=sandbox -c user.email=sandbox@example.invalid \
  am --quiet "$root"/patches/*.patch || exit 1
git -C mutopia log --oneline -7 >"$out/commits.txt"
system=$(nix eval --impure --raw --expr builtins.currentSystem)
rc=0
nix build --print-build-logs --keep-going --out-link result \
  "./mutopia#checks.$system.lilypond" "./mutopia#checks.$system.website" \
  >"$out/build.log" 2>&1 || rc=$?
printf '%s checks: exit %s\n' "$system" "$rc" >>"$out/summary.txt"
grep --invert-match 'no glyph' "$out/build.log" | tail -n 40
for link in result*; do
  [[ -f $link/catalog.json ]] && cp "$link/catalog.json" "$out/"
done
cat "$out/commits.txt" "$out/summary.txt"
exit "$rc"
