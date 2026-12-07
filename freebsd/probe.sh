#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# What the FreeBSD virtual machine offers a native Nixpkgs build: its CPUs,
# memory and disk, the Nix of FreeBSD's packages, an evaluation of the chain at
# $REV, and the first 15 minutes of the stdenv's bootstrap.
set -euxo pipefail

uname -a
sysctl hw.ncpu hw.physmem hw.model
df -h
gpart show || true
swapinfo -h || true

pkg info nix
nix --version
ls -la /usr/local/etc/nix || true
cat /usr/local/etc/nix/nix.conf || true
pw groupshow nixbld || true
nix-instantiate --eval -E builtins.storeDir
nix-instantiate --eval -E builtins.currentSystem

# Single-user Nix as root.  cache.nixos.org has no FreeBSD builds, but its
# fixed-output paths (the sources) are the same on every system.
mkdir -p /usr/local/etc/nix
cat >> /usr/local/etc/nix/nix.conf <<'EOF'
build-users-group =
sandbox = false
experimental-features = nix-command
substituters = https://cache.nixos.org
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=
max-jobs = 2
cores = 0
EOF
nix config show | grep -E '^(sandbox|substituters|build-users-group|system|max-jobs|cores|store) ' || true

fetch -o /tmp/nixpkgs.tar.gz "https://github.com/yzhou216/nixpkgs/archive/$REV.tar.gz"
mkdir /tmp/nixpkgs
tar -xzf /tmp/nixpkgs.tar.gz -C /tmp/nixpkgs --strip-components 1
cd /tmp/nixpkgs
export NIXPKGS_ALLOW_UNSUPPORTED_SYSTEM=1
nix-instantiate -A stdenv
nix-instantiate -A haskell.compiler.ghc622Bootstrap
nix-build --dry-run -A haskell.compiler.ghc622Bootstrap 2>&1 | grep -E 'will be (built|fetched)'

rc=0
timeout 900 nix-build --keep-going --no-out-link -A stdenv || rc=$?
echo "stdenv build: exit $rc after 15 minutes at most"
ls /nix/store | grep -v '\.drv$' | sed 's/^[a-z0-9]\{32\}-//' | sort | head -80
df -h /
du -sh /nix/store
