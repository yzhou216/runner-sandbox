#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: sas/run.sh SYSTEM SHARD SHARDS
#
# Scans every SHARDS-th chunk of the attribute paths of ./nixpkgs for SYSTEM,
# starting at chunk SHARD.  A chunk that fails to evaluate is split in two
# until the failing path is found, so one bad path costs only itself.
set -euo pipefail
sys=$1 shard=$2 shards=$3
chunk=${CHUNK:-300}
here=$(cd "$(dirname "$0")" && pwd)
export sys here
mkdir -p out err
nix-instantiate --readonly-mode --eval --strict --json "$here/list.nix" \
  --arg nixpkgs ./nixpkgs --argstr system "$sys" >paths.json 2>err/list.txt
total=$(jq length paths.json)
echo "paths: $total"

scan() {
  local from=$1 count=$2
  if timeout 2400 nix-instantiate --readonly-mode --eval --strict --json "$here/scan.nix" \
    --arg nixpkgs ./nixpkgs --argstr system "$sys" --arg pathsFile ./paths.json \
    --arg from "$from" --arg count "$count" >"out/$from-$count.json" 2>"err/$from-$count.txt"; then
    rm -f "err/$from-$count.txt"
  elif ((count <= 1)); then
    rm -f "out/$from-$count.json"
    printf '%s\tCRASH\t\t\n' "$(jq -r --argjson i "$from" '.[$i] | join(".")' paths.json)" >>"out/crash-$from.tsv"
  else
    rm -f "out/$from-$count.json"
    local half=$((count / 2))
    scan "$from" "$half"
    scan "$((from + half))" "$((count - half))"
  fi
}
export -f scan

seq 0 "$chunk" "$((total - 1))" | awk -v s="$shard" -v n="$shards" '(NR - 1) % n == s' |
  xargs -P "${JOBS:-3}" -I{} bash -c 'scan {} '"$chunk"

{
  jq -r '.[]' out/*.json
  cat out/crash-*.tsv 2>/dev/null || true
} | sort -u >findings.tsv
echo "structured derivations: $(awk -F'\t' '$2 == "SA"' findings.tsv | wc -l)"
echo "failed paths: $(awk -F'\t' '$2 == "FAIL" || $2 == "CRASH"' findings.tsv | wc -l)"
awk -F'\t' '$2 != "SA" && $2 != "FAIL"' findings.tsv | cut -f2 | sort | uniq -c
