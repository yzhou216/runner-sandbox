#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Drops from the file binary cache $CACHE every store path that no derivation
# in the build closure of the attributes given as arguments produces, so that
# paths of earlier Nixpkgs revisions stop travelling from run to run.  Run it
# in the Nixpkgs checkout, for SYSTEM (default riscv64-linux).
set -euo pipefail

wanted=$RUNNER_TEMP/wanted.txt
args=()
for a in "$@"; do args+=(-A "$a"); done
# An attribute whose default output is not "out", such as jq, prints as
# <drv>!<output>
nix-instantiate --argstr system "${SYSTEM:-riscv64-linux}" "${args[@]}" | sed "s/!.*//" > "$RUNNER_TEMP/drvs.txt"
xargs nix-store -qR < "$RUNNER_TEMP/drvs.txt" | grep '\.drv$' | xargs nix-store -q --outputs | sort -u > "$wanted"
echo "$(wc -l < "$wanted") paths in the build closure"

before=$(find "$CACHE" -name '*.narinfo' | wc -l)
keep=$RUNNER_TEMP/keep-nars.txt
: > "$keep"
for ni in "$CACHE"/*.narinfo; do
  [ -e "$ni" ] || continue
  sp=$(sed -n 's/^StorePath: //p' "$ni")
  if grep -qxF "$sp" "$wanted"; then
    sed -n 's/^URL: //p' "$ni" >> "$keep"
  else
    rm "$ni"
  fi
done
comm -23 <(cd "$CACHE" && find nar -type f | sort) <(sort -u "$keep") | sed "s|^|$CACHE/|" | xargs -r rm
echo "kept $(find "$CACHE" -name '*.narinfo' | wc -l) of $before paths, $(du -sh "$CACHE" | cut -f1)"
