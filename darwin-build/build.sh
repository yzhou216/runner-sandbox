#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds the Darwin systems that darwin-build/targets lists, from the
# commit in flake-check/base with every commit of flake-check/series
# applied, lists what Nix built and what it fetched, and checks what the
# series changes in each system.  It runs on the Bash 3.2 of macOS.
#
# Usage: darwin-build/build.sh
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
top=$(cd "$here/.." && pwd)
out=${RESULTS:-$PWD/results}
work=${WORK:-$(mktemp -d)}
url=${FLAKE_URL:-https://gitlab.com/yiyuz/flake.git}
base=$(grep -v '^#' "$top/flake-check/base" | tr -d '[:space:]')
mkdir -p "$out"

git config --global user.name flake-check
git config --global user.email flake-check@localhost
git config --global advice.detachedHead false
git clone --quiet "$url" "$work/cand"
git -C "$work/cand" checkout --quiet -b candidate "$base"
for p in "$top"/flake-check/series/*.patch; do
  git -C "$work/cand" am --quiet "$p"
done
git -C "$work/cand" log --reverse --format='%h %s' "$base..HEAD" >"$out/series.txt"

r=$out/results.md
status=0
{
  echo "## darwin build"
  echo
  echo "Base \`${base:0:7}\` with the $(grep -c . "$out/series.txt") commits of flake-check/series, tree \`$(git -C "$work/cand" rev-parse --short 'HEAD^{tree}')\`, on $(sw_vers -productName) $(sw_vers -productVersion) $(uname -m), with $(nix --version)."
  echo
  echo '```'
  cat "$out/series.txt"
  echo '```'
  echo
  echo "Free space of /nix before: $(df -h /nix | awk 'NR == 2 { print $4 }')"
  echo
} >"$r"

# One check of the built system, as a line of the results
check() { # description command...
  local what=$1
  shift
  if "$@" >/dev/null 2>&1; then
    echo "- $what: yes" >>"$r"
  else
    echo "- $what: **no**" >>"$r"
    status=1
  fi
}

# The targets come on descriptor 3, so that no command reads them
while read -r t <&3; do
  t=${t%%#*}
  t=$(echo "$t" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
  [ -z "$t" ] && continue
  echo "### \`$t\`" >>"$r"
  echo >>"$r"

  # What Nix would build and what it would fetch, before the build
  nix build --impure --dry-run "$work/cand#$t" >"$out/$t.dry-run" 2>&1 || true
  {
    echo "Dry run:"
    echo
    echo '```'
    grep -E '^these |will be (built|fetched)' "$out/$t.dry-run" || echo "nothing to build or fetch"
    echo '```'
    echo
    echo "Derivations to build:"
    echo
    echo '```'
    awk '/will be built/ { b = 1; next } /^[^ ]/ { b = 0 } b' "$out/$t.dry-run" | head -n 100
    echo '```'
    echo
  } >>"$r"

  start=$(date +%s)
  if ! nix build --impure --keep-going --no-link --print-out-paths -L "$work/cand#$t" >"$out/$t.paths" 2>"$out/$t.log"; then
    status=1
    {
      echo "Build **failed** after $((($(date +%s) - start) / 60)) minutes; last lines:"
      echo
      echo '```'
      grep -v '^\s*$' "$out/$t.log" | tail -n 40
      echo '```'
      echo
    } >>"$r"
    continue
  fi
  p=$(head -n 1 "$out/$t.paths")
  nix path-info -r "$p" >"$out/$t.closure"
  {
    echo "Built in $((($(date +%s) - start) / 60)) minutes: \`$p\`, closure $(nix path-info -Sh "$p" | awk '{ print $2, $3 }') in $(grep -c . "$out/$t.closure") paths."
    echo
    echo "Checks:"
    echo
  } >>"$r"

  check "sw/bin/trip" test -x "$p/sw/bin/trip"
  check "sw/bin/lilypond" test -x "$p/sw/bin/lilypond"
  check "sw/bin/pandoc" test -x "$p/sw/bin/pandoc"
  check "no sw/bin/sshfs" test ! -e "$p/sw/bin/sshfs"
  check "no sw/Applications" test ! -e "$p/sw/Applications"
  check "Applications of system-applications" test -d "$p/Applications"
  check "nix.conf trusts @admin" grep -Eq '^trusted-users = .*@admin' "$p/etc/nix/nix.conf"
  check "nix.conf does not trust @wheel" sh -c "! grep -q '@wheel' '$p/etc/nix/nix.conf'"
  setenv=$(grep -o '/nix/store/[a-z0-9]*-set-environment' "$p/etc/bashrc" | head -n 1 || true)
  check "/opt/homebrew/bin on PATH of set-environment" grep -q '/opt/homebrew/bin' "$setenv"
  {
    echo
    echo '```'
    grep '^trusted-users' "$p/etc/nix/nix.conf" || true
    grep '^export PATH=' "$setenv" || true
    "$p/sw/bin/trip" --version 2>&1 | head -n 1 || true
    "$p/sw/bin/lilypond" --version 2>&1 | head -n 1 || true
    "$p/sw/bin/pandoc" --version 2>&1 | head -n 1 || true
    ls "$p/Applications" || true
    echo '```'
    echo
    echo "Paths of the changed packages in the closure, and whether cache.nixos.org has them:"
    echo
    echo '```'
  } >>"$r"
  grep -E -- '-(lilypond|lilypond-with-fonts|trippy|pandoc-cli|pandoc)-[0-9][^/]*$' "$out/$t.closure" |
    while read -r q; do
      if nix path-info --store https://cache.nixos.org "$q" >/dev/null 2>&1; then
        echo "$q: in cache.nixos.org"
      else
        echo "$q: not in cache.nixos.org"
      fi
    done >>"$r"
  {
    echo '```'
    echo
  } >>"$r"
done 3<"$here/targets"

echo "Free space of /nix after: $(df -h /nix | awk 'NR == 2 { print $4 }')" >>"$r"
exit "$status"
