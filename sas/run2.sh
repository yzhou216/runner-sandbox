#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: sas/run2.sh SYSTEM SHARD SHARDS
#
# Instantiates every SHARDS-th chunk of the attribute paths of ./nixpkgs for
# SYSTEM, then checks every derivation in the closure of those .drv files that
# has structured attributes, inner derivations included, with check.jq.
set -euo pipefail
sys=$1 shard=$2 shards=$3
chunk=${CHUNK:-300}
here=$(cd "$(dirname "$0")" && pwd)
export sys here
mkdir -p inst err
nix-instantiate --readonly-mode --eval --strict --json "$here/list.nix" \
  --arg nixpkgs ./nixpkgs --argstr system "$sys" >paths.json 2>err/list.txt
total=$(jq length paths.json)
echo "paths: $total"

inst() {
  local from=$1 count=$2
  if timeout 2400 nix-instantiate "$here/inst.nix" \
    --arg nixpkgs ./nixpkgs --argstr system "$sys" --arg pathsFile ./paths.json \
    --arg from "$from" --arg count "$count" >"inst/$from-$count.txt" 2>"err/$from-$count.txt"; then
    rm -f "err/$from-$count.txt"
  elif ((count <= 1)); then
    rm -f "inst/$from-$count.txt"
    jq -r --argjson i "$from" '.[$i] | join(".")' paths.json >>"inst/crash-$from.txt"
  else
    rm -f "inst/$from-$count.txt"
    local half=$((count / 2))
    inst "$from" "$half"
    inst "$((from + half))" "$((count - half))"
  fi
}
export -f inst

seq 0 "$chunk" "$((total - 1))" | awk -v s="$shard" -v n="$shards" '(NR - 1) % n == s' |
  xargs -P "${JOBS:-3}" -I{} bash -c 'inst {} '"$chunk"

cat inst/[0-9]*.txt | sed "s/!.*//" | sort -u >roots.txt
echo "roots: $(wc -l <roots.txt)"
xargs -n 2000 nix-store --query --requisites <roots.txt | grep '\.drv$' | sort -u >closure.txt
echo "closure: $(wc -l <closure.txt)"
xargs -n 2000 grep -l --fixed-strings '"__json"' <closure.txt >structured.txt || true
echo "structured: $(wc -l <structured.txt)"
xargs -n 500 nix derivation show <structured.txt | jq -r -f "$here/check.jq" | sort -u >findings.tsv
cut -f3 findings.tsv | sort | uniq -c
cat inst/crash-*.txt 2>/dev/null | sort -u >crashed.txt || true
echo "crashed paths: $(wc -l <crashed.txt)"
# Fail when the derivations were not parsed, as with an unknown JSON format
(($(awk -F'\t' '$3 == "SA"' findings.tsv | wc -l) > 0))
