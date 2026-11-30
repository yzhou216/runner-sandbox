#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs as root on the live system and prints, every 5 seconds until
# /root/stop-sampling exists, one line of memory and tmpfs use in MiB:
#
#   inuse     MemTotal - MemAvailable, so RAM that the kernel cannot
#             reclaim, tmpfs included
#   shmem     tmpfs and shared memory
#   swap      swap in use, zram and the swap partition of the target
#   rwstore   used on /nix/.rw-store, the tmpfs under the overlay of
#             /nix/store
#   root      used on /, the tmpfs that holds /tmp, /root, /home, and
#             /nix/var
#   tmp       size of /tmp
#   livebuild size of /nix/var/nix/b, where Lix builds by default
#   target    used on the target filesystem, when mounted
#   tgtbuild  size of /mnt/nix/var/nix/b
#   psi       memory pressure, the share of time all tasks stalled

meminfo() {
  awk -v k="$1:" '$1 == k { print int($2 / 1024) }' /proc/meminfo
}

used() {
  df -m --output=used "$1" 2>/dev/null | tail -n 1 | tr -d ' '
}

size() {
  if [ -d "$1" ]; then
    du -sxm "$1" 2>/dev/null | cut -f1
  else
    echo -
  fi
}

while [ ! -e /root/stop-sampling ]; do
  total=$(meminfo MemTotal)
  avail=$(meminfo MemAvailable)
  target=-
  for mnt in /mnt /mnt/disko-install-root; do
    if mountpoint -q "$mnt"; then
      target=$(used "$mnt")
    fi
  done
  echo "$(date -u +%T)" \
    "inuse=$((total - avail))" \
    "shmem=$(meminfo Shmem)" \
    "swap=$(($(meminfo SwapTotal) - $(meminfo SwapFree)))" \
    "rwstore=$(used /nix/.rw-store)" \
    "root=$(used /)" \
    "tmp=$(size /tmp)" \
    "livebuild=$(size /nix/var/nix/b)" \
    "target=$target" \
    "tgtbuild=$(size /mnt/nix/var/nix/b)" \
    "psi=$(awk '$1 == "full" { sub("avg10=", "", $2); print $2 }' /proc/pressure/memory)"
  sleep 5
done
