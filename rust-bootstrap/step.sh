#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds one attribute of rust-bootstrap/default.nix against the Nixpkgs
# source tree in ./nixpkgs, after importing the binary caches below
# $CACHES_IN, then saves the closure of its outputs as a binary cache in
# ./cache-out.  An attribute whose outputs a cache already holds is not built
# again.
#
# Usage: step.sh <attribute>
set -euo pipefail

attr=$1
mkdir -p logs

# A binary cache has the closures of the outputs that *.outputs lists.
# Copying those paths copies their closures in order, which --all does not.
for cache in "${CACHES_IN:-/nonexistent}"/*/cache-out; do
  [ -d "$cache" ] || continue
  mapfile -t paths < <(cat "$cache"/*.outputs)
  echo "importing from $cache:"
  printf '  %s\n' "${paths[@]}"
  nix copy --no-check-sigs --from "file://$cache" "${paths[@]}"
done

drv=$(nix-instantiate rust-bootstrap --arg nixpkgs ./nixpkgs -A "$attr")
mapfile -t outputs < <(nix-store -q --outputs "$drv")
echo "$attr: $drv"
printf '  %s\n' "${outputs[@]}"

if nix-store --check-validity "${outputs[@]}" 2>/dev/null; then
  echo "$attr: already built"
else
  start=$(date +%s)
  # Exit status of nix-store, not of tee
  if ! nix-store --realise "$drv" 2>&1 | tee "logs/$attr.log"; then
    nix-store -l "$drv" > "logs/$attr-drv.log" 2>&1 || true
    exit 1
  fi
  echo "$attr: built in $(( ($(date +%s) - start) / 60 )) minutes"
fi

printf '%s\n' "${outputs[@]}" > "logs/$attr.outputs"
nix path-info -Sh "${outputs[@]}"
nix copy --to "file://$PWD/cache-out?compression=zstd" "${outputs[@]}"
cp "logs/$attr.outputs" cache-out/
du -sh cache-out
