#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs as root in the live system.  The reduction with the nix of the
# system and with the nix that the wrapper of disko-install puts first
# in PATH, then disko-install itself in dry-run mode on a flake without
# nixosConfigurations: past getFlake, it fails on the missing attribute
# instead.

set -u
export OWNER=nixos:users

wrapper=$(readlink -f "$(command -v disko-install)")
disko_nix=$(grep -oE '/nix/store/[a-z0-9]{32}-nix-[0-9][^/:]*/bin' "$wrapper" | head -n 1)
echo "disko-install: $wrapper"
echo "nix in the wrapper of disko-install: $disko_nix"
grep -E 'PATH' "$wrapper" | cut -c 1-400

bash /root/flake-metadata.sh system-nix /run/current-system/sw/bin /home/nixos/f-system
bash /root/flake-metadata.sh disko-nix "$disko_nix" /home/nixos/f-disko

dir=/home/nixos/f-dry
mkdir -p "$dir"
git -C "$dir" init -q
printf '{ outputs = _: { answer = "dry-%s"; }; }\n' "$(date +%s%N)" >"$dir/flake.nix"
git -C "$dir" add flake.nix
git -C "$dir" -c user.name=probe -c user.email=probe@localhost commit -qm probe
chown -R "$OWNER" "$dir"

echo "== disko-install --dry-run, as from the live system"
disko-install --dry-run --flake "$dir#x" --disk main /dev/vda 2>&1 | tail -n 12
echo "== nix flake prefetch with the nix of the system, then disko-install --dry-run again"
nix --extra-experimental-features 'nix-command flakes' flake prefetch "$dir" 2>&1 | tail -n 2
disko-install --dry-run --flake "$dir#x" --disk main /dev/vda 2>&1 | tail -n 12
