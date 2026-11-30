#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs as root in the live system, under sudo as the nixos user.  The
# reduction with the nix of the system and with the nix that the
# wrapper of disko-install puts first in PATH, then disko-install
# itself in dry-run mode on a flake without nixosConfigurations: past
# getFlake, it fails on the missing attribute instead.  Each check gets
# a fresh flake, whose source is not in the store yet.

set -u
export OWNER=nixos:users

fresh_flake() {
  local dir=$1
  mkdir -p "$dir"
  git -C "$dir" init -q
  printf '{ outputs = _: { answer = "%s"; }; }\n' "$dir-$(date +%s%N)" >"$dir/flake.nix"
  git -C "$dir" add flake.nix
  git -C "$dir" -c user.name=probe -c user.email=probe@localhost commit -qm probe
  chown -R "$OWNER" "$dir"
}

echo "SUDO_UID=${SUDO_UID-unset} USER=$(id -un)"
wrapper=$(readlink -f "$(command -v disko-install)")
disko_nix=$(grep -oE '/nix/store/[a-z0-9]{32}-nix-[0-9][^/:]*/bin' "$wrapper" | head -n 1)
echo "disko-install: $wrapper"
echo "nix in the wrapper of disko-install: $disko_nix"

bash /root/flake-metadata.sh system-nix /run/current-system/sw/bin /home/nixos/f-system
bash /root/flake-metadata.sh disko-nix "$disko_nix" /home/nixos/f-disko

echo "== disko-install --dry-run, as from the live system"
fresh_flake /home/nixos/f-dry
disko-install --dry-run --flake /home/nixos/f-dry#x --disk main /dev/vda 2>&1 | tail -n 12

echo "== disko-install with fix.patch of disko-install-fix, --dry-run"
fresh_flake /home/nixos/f-fixed
/tmp/disko-install-fixed --dry-run --flake /home/nixos/f-fixed#x --disk main /dev/vda 2>&1 |
  tail -n 12

echo "== nix flake prefetch with the nix of the system, then disko-install --dry-run"
fresh_flake /home/nixos/f-prefetch
nix --extra-experimental-features 'nix-command flakes' flake prefetch /home/nixos/f-prefetch 2>&1 |
  tail -n 2
disko-install --dry-run --flake /home/nixos/f-prefetch#x --disk main /dev/vda 2>&1 | tail -n 12
