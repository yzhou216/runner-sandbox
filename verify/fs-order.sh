#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: fs-order.sh NIXPKGS ATTR LABEL
#
# Build ATTR with the build directory on ext4, then rebuild it with the build
# directory on tmpfs, where a directory lists its entries in another order.
# Exits non-zero when the two outputs differ.
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
. "$here/lib.sh"
nixpkgs=$(readlink -f "$1")
attr=$2
label=$3
OUT=${OUT:-$PWD/out}
mkdir -p "$OUT"

setdir() {
  # The daemon reads the build directory from its configuration
  sudo sed -i '/^build-dir/d' /etc/nix/nix.conf
  echo "build-dir = $1" | sudo tee -a /etc/nix/nix.conf > /dev/null
  sudo systemctl restart nix-daemon
  sleep 2
}

df -T / | tee "$OUT/fs.txt"
sudo mkdir -p /var/build-ext4 /mnt/build-tmpfs
sudo mount -t tmpfs -o size=24G tmpfs /mnt/build-tmpfs
df -T /var/build-ext4 /mnt/build-tmpfs | tee -a "$OUT/fs.txt"

setdir /var/build-ext4
out=$(nix build -L --no-link --print-out-paths -f "$nixpkgs" "$attr" 2> "$OUT/$label-build.log")
echo "$label built on ext4: $out" | tee -a "$OUT/summary.txt"
ar t "$out/lib64/libstdc++.a" > "$OUT/$label-members-ext4.txt"

setdir /mnt/build-tmpfs
status=0
rebuild "$nixpkgs" "$attr" "$label-rebuild-tmpfs" || status=$?
# A differing rebuild is kept as <output>.check
if [ -d "$out.check" ]; then
  ar t "$out.check/lib64/libstdc++.a" > "$OUT/$label-members-tmpfs.txt"
  diff "$OUT/$label-members-ext4.txt" "$OUT/$label-members-tmpfs.txt" > "$OUT/$label-members.diff" || true
  echo "$label members differing lines: $(grep -c '^[<>]' "$OUT/$label-members.diff")" | tee -a "$OUT/summary.txt"
else
  echo "$label: no .check output, the rebuild matched" | tee -a "$OUT/summary.txt"
fi
echo "$label rebuild on tmpfs exit status $status" | tee -a "$OUT/summary.txt"
exit "$status"
