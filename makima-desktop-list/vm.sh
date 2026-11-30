#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds one test of vm.nix, withoutPr or withPr, with the flake at the
# commit in vm.flake and the diff of the change of this session, and
# copies its report, results, and screenshots into <result directory>.
#
# Usage: vm.sh <attribute> <result directory>
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
attr=$1
out=$(realpath -m "$2")
work=$(mktemp -d)
mkdir -p "$out"
rev=$(grep -v '^#' "$here/vm.flake" | tr -d '[:space:]')

git clone --quiet https://gitlab.com/yiyuz/flake.git "$work/flake"
git -C "$work/flake" checkout --quiet "$rev"
"$here/fetch.sh" "$work/makima" "$out"

expr="(import $here/vm.nix { flakePath = \"$work/flake\"; prDiff = $out/pr.diff; }).$attr"
r=$out/results.md
echo "### $attr" >"$r"
# The patches of the package of each variant, by name
nix eval --impure --raw --expr "builtins.concatStringsSep \" \" (map baseNameOf $expr.nodes.machine.services.makima.package.patches)" \
  >"$out/patches.txt" 2>"$out/eval.log" || true
echo "- makima patches: $(cat "$out/patches.txt")" >>"$r"
status=0
if nix build --impure --keep-going --no-link --print-out-paths -L --expr "$expr" >"$out/paths" 2>"$out/build.log"; then
  echo "- \`$attr\`: passed" >>"$r"
else
  status=1
  echo "- \`$attr\`: **failed**; last lines:" >>"$r"
  { echo; echo '```'; grep -v '^\s*$' "$out/build.log" | tail -n 40; echo '```'; echo; } >>"$r"
fi
p=$(head -n 1 "$out/paths" || true)
if [ -n "$p" ]; then
  cp -r "$p"/. "$out/test/" 2>/dev/null || { mkdir -p "$out/test" && cp -r "$p"/. "$out/test/"; }
fi
# The report of the test, from its output or, if it failed, its log
if [ -f "$out/test/report.txt" ]; then
  { echo; echo '```'; cat "$out/test/report.txt"; echo '```'; } >>"$r"
else
  { echo; echo '```'; grep -o 'REPORT: .*' "$out/build.log" | cut -c9- || true; echo '```'; } >>"$r"
fi
exit "$status"
