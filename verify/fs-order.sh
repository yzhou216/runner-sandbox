#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: fs-order.sh NIXPKGS ATTR LABEL
#
# Get ATTR (built here, or fetched from the binary cache when it has it), then
# rebuild it with the build directory on ext4 and again on tmpfs, where a
# directory lists its entries in another order.  Record the member list of
# libstdc++.a that each build made.  Exits non-zero when a rebuild differs from
# the stored output.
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

sudo mkdir -p /var/build-ext4 /mnt/build-tmpfs
sudo mount -t tmpfs -o size=24G,mode=0755 tmpfs /mnt/build-tmpfs
df -T / /var/build-ext4 /mnt/build-tmpfs | tee "$OUT/fs.txt"

setdir /var/build-ext4
out=$(nix build -L --no-link --print-out-paths -f "$nixpkgs" "$attr" 2> "$OUT/$label-build.log")
echo "$label stored output: $out" | tee -a "$OUT/summary.txt"
ar t "$out/lib64/libstdc++.a" > "$OUT/$label-members-stored.txt"

status=0
check() {
  local fs=$1 dir=$2 st=0
  setdir "$dir"
  rebuild "$nixpkgs" "$attr" "$label-rebuild-$fs" || st=$?
  echo "$label rebuild on $fs exit status $st" | tee -a "$OUT/summary.txt"
  # A differing rebuild is kept as <output>.check
  if [ -d "$out.check" ]; then
    ar t "$out.check/lib64/libstdc++.a" > "$OUT/$label-members-$fs.txt"
  else
    cp "$OUT/$label-members-stored.txt" "$OUT/$label-members-$fs.txt"
  fi
  [ "$st" -eq 0 ] || status=1
}
check ext4 /var/build-ext4
check tmpfs /mnt/build-tmpfs

for fs in ext4 tmpfs; do
  echo "$label members, stored against $fs build: $(diff "$OUT/$label-members-stored.txt" "$OUT/$label-members-$fs.txt" | grep -c '^[<>]') differing lines" | tee -a "$OUT/summary.txt"
done
echo "$label members, ext4 against tmpfs build: $(diff "$OUT/$label-members-ext4.txt" "$OUT/$label-members-tmpfs.txt" | grep -c '^[<>]') differing lines" | tee -a "$OUT/summary.txt"
exit "$status"
