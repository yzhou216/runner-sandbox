#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs as root in the live system until /root/stop-sampling exists.
# Every 2 seconds, prints the MiB used on / of the live system, which
# is tmpfs, and on /mnt, and every file named big outside the stores,
# which is the large temporary file of the probe, with its size.

used() {
  df -m --output=used "$1" | tail -n 1 | tr -d ' '
}

until [ -e /root/stop-sampling ]; do
  big=$(find / /mnt -xdev \( -path /nix/store -o -path /mnt/nix/store \) -prune \
    -o -name big -type f -printf '%p:%s ' 2>/dev/null)
  echo "$(date +%T) live_root=$(used /) target=$(used /mnt) big=[${big% }]"
  sleep 2
done
