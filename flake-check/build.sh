#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds the flake attributes listed in flake-check/build, from the base
# commit with flake-check/flake.patch applied, and lists the files and the
# runtime closure of each output.  A line @<name> builds attribute <name>
# of flake-check/build.nix instead, for a derivation that no flake
# attribute names.  BUILD_LIST names another list, such as
# flake-check/build-darwin for the job on macOS.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
out=${RESULTS:-$PWD/results}
work=${WORK:-$(mktemp -d)}
url=${FLAKE_URL:-https://gitlab.com/yiyuz/flake.git}
base=$(grep -v '^#' "$here/base" | tr -d '[:space:]')
mkdir -p "$out"

git config --global user.name flake-check
git config --global user.email flake-check@localhost
git clone --quiet "$url" "$work/cand"
git -C "$work/cand" checkout --quiet "$base"
if [ -s "$here/base.patch" ] && grep -q '^diff --git ' "$here/base.patch"; then
  git -C "$work/cand" apply --index --whitespace=nowarn "$here/base.patch"
  git -C "$work/cand" commit --quiet -m "flake-check: base.patch"
fi
# The tree before flake.patch, for attributes of build.nix that compare
git clone --quiet "$work/cand" "$work/base"
if [ -s "$here/flake.patch" ] && grep -q '^diff --git ' "$here/flake.patch"; then
  git -C "$work/cand" apply --index --whitespace=nowarn "$here/flake.patch"
  git -C "$work/cand" commit --quiet -m candidate
  (cd "$work/cand" && nix flake lock) || true
fi

r=$out/results.md
echo "## flake-check (build)" >"$r"
echo >>"$r"
status=0
while read -r t; do
  t=${t%%#*}
  # Trimmed without xargs, which would drop the quotes of an attribute
  # name such as "t3code.service"
  t=$(echo "$t" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
  [ -z "$t" ] && continue
  case $t in
    @*) installable=(--expr "(import $here/build.nix { flakePath = \"$work/cand\"; basePath = \"$work/base\"; }).${t#@}") ;;
    *) installable=("$work/cand#$t") ;;
  esac
  if nix build --impure --keep-going --no-link --print-out-paths -L "${installable[@]}" >"$out/$t.paths" 2>"$out/$t.log"; then
    echo "- \`$t\`: built" >>"$r"
    # Each output, with its file listing in the JSON of `nix store ls`,
    # for checks of what buildEnv links from it
    while read -r p; do
      echo "  - \`$p\`" >>"$r"
      # A report that the derivation writes goes into the results
      if [ -f "$p/report.txt" ]; then
        {
          echo
          echo '```'
          cat "$p/report.txt"
          echo '```'
          echo
        } >>"$r"
      fi
      nix store ls --recursive --json "$p" >"$out/$(basename "$p").ls.json"
      nix path-info -r "$p" >"$out/$(basename "$p").closure"
    done <"$out/$t.paths"
  else
    status=1
    echo "- \`$t\`: **failed**; last lines:" >>"$r"
    {
      echo
      echo '```'
      grep -v '^\s*$' "$out/$t.log" | tail -n 30
      echo '```'
      echo
    } >>"$r"
  fi
done <"${BUILD_LIST:-$here/build}"
exit "$status"
