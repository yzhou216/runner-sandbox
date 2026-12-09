#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Realises the outputs listed by outputs.nix for the Nixpkgs checkout NIXPKGS
# and writes, into the directory OUT: labels.tsv (label, store path),
# refs.tsv (store path, references, for the closure of the outputs),
# store.tar.zst (the trees of the labelled outputs, named by base name) and
# build.log.  Needs SYSTEM.  Nix and jq must be in PATH.
set -euo pipefail

nixpkgs=$(realpath "$1")
out=$2
here=$(dirname "$(realpath "$0")")
mkdir -p "$out"

nix-instantiate --eval --json --strict --arg nixpkgs "$nixpkgs" \
  --argstr system "$SYSTEM" -A manifest "$here/outputs.nix" > "$out/outputs.json"
jq -r 'to_entries[] | "\(.key)\t\(.value.path)"' "$out/outputs.json" > "$out/labels.tsv"
nix-instantiate --arg nixpkgs "$nixpkgs" --argstr system "$SYSTEM" -A drvs "$here/outputs.nix" | sed "s/!.*//" | sort -u > "$out/drvs.txt"
echo "$(wc -l < "$out/labels.tsv") outputs of $(wc -l < "$out/drvs.txt") derivations"

# Realise every output of every derivation, from the caches or by building
xargs nix-store --realise --keep-going --log-lines 100 < "$out/drvs.txt" > "$out/realised.txt" 2> "$out/build.log" ||
  { tail -n 100 "$out/build.log"; exit 1; }
grep -E '^(these|building|copying path|  /nix/store|error)' "$out/build.log" | head -n 400 || true

cut -f 2 "$out/labels.tsv" | xargs nix-store --query --requisites > "$out/closure.txt"
while read -r p; do
  printf '%s\t%s\n' "$p" "$(nix-store --query --references "$p" | tr '\n' ' ')"
done < "$out/closure.txt" > "$out/refs.tsv"
echo "closure: $(wc -l < "$out/closure.txt") paths"

cut -f 2 "$out/labels.tsv" | sort -u | sed 's|^/nix/store/||' |
  tar -C /nix/store --sort=name --numeric-owner -cf - -T - | zstd -T0 -3 > "$out/store.tar.zst"
du -sh "$out/store.tar.zst"
