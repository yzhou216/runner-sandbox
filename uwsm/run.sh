#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs nixosTests.uwsm of nixpkgs at NIXPKGS_REV with the patches in
# uwsm/patches.  With "without-fix", only the patch that adds the test is
# applied, and the test must fail on a leaked guard; with "with-fix", both
# are applied and the test must pass.
set -euo pipefail
variant=$1
rev=${NIXPKGS_REV:?}
out=$PWD/results
mkdir -p "$out"
src=$RUNNER_TEMP/nixpkgs
mkdir -p "$src"
curl -fsSL "https://github.com/NixOS/nixpkgs/archive/$rev.tar.gz" | tar -xz --strip-components=1 -C "$src"
case $variant in
without-fix) patches=(uwsm/patches/0002-*.patch) ;;
with-fix) patches=(uwsm/patches/*.patch) ;;
*) echo "unknown variant $variant"; exit 2 ;;
esac
for p in "${patches[@]}"; do
  echo "applying $p" | tee -a "$out/summary"
  patch -d "$src" -p1 <"$p"
done
status=0
nix-build "$src" -A nixosTests.uwsm -L --no-out-link >"$out/test.log" 2>&1 || status=$?
tail -n 40 "$out/test.log"
echo "nix-build exited with $status" | tee -a "$out/summary"
case $variant in
without-fix)
  test "$status" != 0
  grep -q 'leaked into the user manager' "$out/test.log"
  echo "the test caught the leaked guard" | tee -a "$out/summary"
  ;;
with-fix)
  test "$status" = 0
  echo "the test passed" | tee -a "$out/summary"
  ;;
esac
