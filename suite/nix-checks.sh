#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds every check of a flake for one system and records how each ended:
#
#   suite/nix-checks.sh FLAKE_DIR SYSTEM OUT_DIR
#
# All checks build in one `nix build --keep-going`, so one failure does not
# stop the rest.  Afterwards OUT_DIR/logs/<check>.log holds each check's
# build log and OUT_DIR/summary.tsv its status: pass, fail (built and
# failed), or not-built (a dependency failed first).  It exits 1 unless every
# check passed.
set -uo pipefail
flake=./${1#./} system=$2 out=$3
mkdir -p "$out/logs"

{
  uname -a
  nix --version
  nix flake metadata "$flake" 2>&1
} > "$out/versions.txt" 2>&1

checks=$(nix eval --raw "$flake#checks.$system" \
  --apply 'c: builtins.concatStringsSep "\n" (builtins.attrNames c)') || exit 1
printf '%s\n' "$checks" > "$out/checks.txt"
attrs=()
while read -r check; do
  attrs+=("$flake#checks.$system.$check")
done <<< "$checks"

start=$(date +%s)
nix build -L --keep-going --no-link "${attrs[@]}" 2>&1 | tee "$out/nix-build.log"
build=${PIPESTATUS[0]}
echo "nix build exited $build after $(($(date +%s) - start))s" | tee -a "$out/nix-build.log"

status=0
: > "$out/summary.tsv"
while read -r check; do
  ref="$flake#checks.$system.$check"
  drv=$(nix eval --raw "$ref.drvPath")
  if nix path-info "$ref" > /dev/null 2>&1; then
    result=pass
    nix log "$drv" > "$out/logs/$check.log" 2>&1
  elif nix log "$drv" > "$out/logs/$check.log" 2>&1; then
    result=fail status=1
  else
    result=not-built status=1
  fi
  printf '%s\t%s\t%s\n' "$check" "$result" "$drv" | tee -a "$out/summary.tsv"
done <<< "$checks"

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### $flake on $system"
    echo
    echo '| check | result |'
    echo '| --- | --- |'
    awk -F '\t' '{printf "| %s | %s |\n", $1, $2}' "$out/summary.tsv"
  } >> "$GITHUB_STEP_SUMMARY"
fi
[ "$build" -eq 0 ] || status=1
exit "$status"
