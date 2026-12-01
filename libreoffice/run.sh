#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds libreoffice/check.nix for one variant, base or patched, into
# results/: the Nix log, then what the derivation wrote.
set -euo pipefail
variant=$1
case $variant in
base) patched=false ;;
patched) patched=true ;;
*) echo "unknown variant: $variant" >&2; exit 2 ;;
esac

mkdir -p results
df -h / /nix | tee results/df-before.txt
nix build -L -f libreoffice/check.nix --argstr rev "$NIXPKGS_REV" \
  --arg patched "$patched" -o result 2>&1 | tee results/nix-build.log
cp -r --no-preserve=mode result/. results/
df -h / /nix | tee results/df-after.txt
