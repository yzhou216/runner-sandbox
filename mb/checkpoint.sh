#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Copies every valid store path that appeared since $RUNNER_TEMP/before.txt
# into the file binary cache $CACHE, and packs the cache and the build logs
# for upload.
set -euo pipefail

ls /nix/store > "$RUNNER_TEMP/after.txt"
comm -13 "$RUNNER_TEMP/before.txt" "$RUNNER_TEMP/after.txt" | grep -v '\.drv$' | sed 's|^|/nix/store/|' |
  while read -r p; do nix-store --check-validity "$p" 2> /dev/null && echo "$p"; done > "$RUNNER_TEMP/new.txt" || true
echo "$(wc -l < "$RUNNER_TEMP/new.txt") new paths"
xargs -r nix copy --to "file://$CACHE?compression=zstd" < "$RUNNER_TEMP/new.txt"
echo "$(find "$CACHE" -name '*.narinfo' | wc -l) paths, $(du -sh "$CACHE" | cut -f1)"
tar -C "$RUNNER_TEMP" -cf "$RUNNER_TEMP/nix-cache.tar" nix-cache
sudo tar -C /nix/var/log/nix -cf "$RUNNER_TEMP/logs.tar" drvs || true
sudo chown "$(id -u)" "$RUNNER_TEMP/logs.tar" || true
