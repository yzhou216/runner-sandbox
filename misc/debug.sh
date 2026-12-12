#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Debug builds: probes inside c-blosc2, vlang and virtnbdbackup builds.
set -uo pipefail
mkdir -p nixpkgs results
curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" |
  tar -xz --strip-components=1 -C nixpkgs
nix config show sandbox
cp misc/dbg.nix dbg.nix
for a in c-blosc2 vlang virtnbdbackup; do
  nix-build --no-out-link --timeout 3000 dbg.nix -A $a >results/$a.log 2>&1
  echo "=== $a rc=$?"
  command grep -a "PROBE\|^run \|pkgconfig\|rror" results/$a.log | cut -c1-300 | head -80
done
