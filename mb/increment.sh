#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Copies every valid store path that appeared since $RUNNER_TEMP/before.txt
# into the file binary cache $CACHE, then packs the cache files that no
# earlier artifact of this job holds into $RUNNER_TEMP/up/$1.tar, for upload
# as the artifact $1.  Prints "new=1" to $GITHUB_OUTPUT when there is
# something to upload.  $RUNNER_TEMP/uploaded.txt lists the cache files
# already uploaded or downloaded.
set -euo pipefail
name=$1

ls /nix/store > "$RUNNER_TEMP/after.txt"
comm -13 "$RUNNER_TEMP/before.txt" "$RUNNER_TEMP/after.txt" | grep -v '\.drv$' | sed 's|^|/nix/store/|' |
  while read -r p; do nix-store --check-validity "$p" 2> /dev/null && echo "$p"; done > "$RUNNER_TEMP/new.txt" || true
echo "$(wc -l < "$RUNNER_TEMP/new.txt") new store paths"
xargs -r nix copy --to "file://$CACHE?compression=zstd" < "$RUNNER_TEMP/new.txt"

touch "$RUNNER_TEMP/uploaded.txt"
(cd "$RUNNER_TEMP" && find nix-cache -type f | sort) > "$RUNNER_TEMP/files.txt"
comm -13 <(sort "$RUNNER_TEMP/uploaded.txt") "$RUNNER_TEMP/files.txt" > "$RUNNER_TEMP/increment.txt"
echo "$(find "$CACHE" -name '*.narinfo' | wc -l) paths, $(du -sh "$CACHE" | cut -f1); $(wc -l < "$RUNNER_TEMP/increment.txt") files to upload"
rm -rf "$RUNNER_TEMP/up"
mkdir -p "$RUNNER_TEMP/up"
if [ -s "$RUNNER_TEMP/increment.txt" ]; then
  tar -C "$RUNNER_TEMP" -cf "$RUNNER_TEMP/up/$name.tar" -T "$RUNNER_TEMP/increment.txt"
  cat "$RUNNER_TEMP/increment.txt" >> "$RUNNER_TEMP/uploaded.txt"
  echo "new=1" >> "$GITHUB_OUTPUT"
fi
sudo tar -C /nix/var/log/nix -cf "$RUNNER_TEMP/logs.tar" drvs || true
sudo chown "$(id -u)" "$RUNNER_TEMP/logs.tar" || true
