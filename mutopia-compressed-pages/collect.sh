#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: collect.sh SHARD OUT
#
# Run at the root of a MutopiaProject checkout after make pieces.  Writes
# OUT, a tar file with the checksum of every file under dist/ftp, the logs
# and metadata of the pieces, and dist/ftp of each piece whose log has a
# compressed page or a score engraved again, which compare.sh reads.

set -o errexit -o nounset -o pipefail

shard=$1
out=$2
mkdir -p results

# Checksum of every published file, by its path under dist/ftp
(cd dist/ftp && find . -type f -print0 | LC_ALL=C sort --zero-terminated |
  xargs --null --no-run-if-empty sha256sum) >"results/sums-$shard.txt"

# Pieces whose PDFs to keep
grep --recursive --files-with-matches --extended-regexp \
  'has been compressed|engraved again with page-breaking' build/logs |
  sed 's#^build/logs/##; s#\.log$##' | LC_ALL=C sort >"results/kept-$shard.txt" || true

{
  printf '%s\n' results build/logs build/meta
  sed 's#^#dist/ftp/#' "results/kept-$shard.txt" | while IFS= read -r dir; do
    [[ ! -d $dir ]] || printf '%s\n' "$dir"
  done
} >results/files.txt
tar --create --file="$out" --files-from=results/files.txt
