#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds Go bootstrapped from gccgo in the Nixpkgs tree ./new, checks that
# its derivations do not use the binary bootstrap, and builds the test
# packages with it.
set -euo pipefail
mkdir -p logs

# Binary bootstrap derivations are named go-<version>-<goos>-<goarch>-bootstrap
for attr in go_1_26 go_1_27; do
  drv=$(nix-instantiate ./new -A "$attr")
  nix-store -qR "$drv" | grep -E -- '-(go|gccgo)[^/]*\.drv$' |
    tee "logs/$attr-chain.txt"
  if grep -E -- '-bootstrap\.drv$|\.(linux|darwin|freebsd)-[a-z0-9]+\.tar\.gz\.drv$' "logs/$attr-chain.txt"; then
    echo "$attr still depends on the binary bootstrap"
    exit 1
  fi
done

start=$(date +%s)
nix-build ./new -A go_1_26.goBootstrap -o result-bootstrap 2>&1 | tee logs/bootstrap.log
echo "bootstrap chain built in $(( ($(date +%s) - start) / 60 )) minutes"
result-bootstrap/share/go/bin/go version

start=$(date +%s)
nix-build ./new --keep-going -o result \
  -A go_1_26 -A go_1_27 \
  -A go_1_26.tests -A go_1_27.tests \
  -A gojq -A fzf -A hello-go 2>&1 | tee logs/build.log
echo "go and test packages built in $(( ($(date +%s) - start) / 60 )) minutes"

for out in result*; do
  echo "$out -> $(readlink "$out")"
done | tee logs/results.txt
for attr in go_1_26 go_1_27; do
  go=$(nix-build ./new -A "$attr" --no-out-link)
  "$go/bin/go" version | tee -a logs/versions.txt
  nix-store -qR "$go" | tee "logs/$attr-closure.txt"
done
