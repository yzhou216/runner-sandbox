#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds cc-switch-cli/build.nix with variant $1 from the Nixpkgs commit REV,
# writes the build log, without its prefix, to out/nix-$1.log, and checks that the three darwin
# tests ran and passed.
set -euo pipefail

variant=$1
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p out nixpkgs
log=$PWD/out/nix-$variant.log

curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" |
  tar -xz --strip-components=1 -C nixpkgs
nix config show sandbox

status=0
nix-build --no-out-link -L "$here/build.nix" \
  --arg nixpkgs "$PWD/nixpkgs" --argstr variant "$variant" 2>&1 |
  sed -E 's/^cc-switch-cli> //' >"$log" || status=$?
echo "nix-build exit status: $status"

for test in init_rejects_unsafe_config_dir \
  a_publish_that_fails_midway_keeps_its_staged_file_and_rolls_forward_later \
  a_publish_that_fails_on_the_first_file_changes_nothing; do
  grep -E "test [a-z_:]*::$test \.\.\. " "$log" || echo "$test: not run"
done
grep -E "^failures:$" -A40 "$log" | grep -E "^    [a-z_:]+$" || true
grep -E "test result:" "$log" || true
exit "$status"
