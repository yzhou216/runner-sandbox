#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: chain.sh FIXED-NIXPKGS BASE-NIXPKGS PART PARTS
#
# Build minimal-bootstrap.test of the fixed tree, then rebuild every
# non-fixed-output derivation of its closure that the unfixed tree does not
# have, and report which rebuilds differ.  PART of PARTS selects every PARTS-th
# derivation of the sorted list, so that jobs can share the rebuilds.  Every
# job builds the whole closure first, which is what the changed derivations
# need as inputs.
set -uo pipefail
here=$(dirname "$(readlink -f "$0")")
. "$here/lib.sh"
fixed=$(readlink -f "$1")
base=$(readlink -f "$2")
part=$3
parts=$4
system=${SYSTEM:-x86_64-linux}
OUT=${OUT:-$PWD/out}
mkdir -p "$OUT/reports"

root_fixed=$(nix-instantiate --quiet --argstr system "$system" "$fixed" -A minimal-bootstrap.test) || exit 1
root_base=$(nix-instantiate --quiet --argstr system "$system" "$base" -A minimal-bootstrap.test) || exit 1
nix-store -qR "$root_fixed" | grep '\.drv$' | sort -u > "$OUT/closure-fixed.txt"
nix-store -qR "$root_base" | grep '\.drv$' | sort -u > "$OUT/closure-base.txt"
comm -13 "$OUT/closure-base.txt" "$OUT/closure-fixed.txt" > "$OUT/changed-all.txt"
# Fixed-output derivations only download a source
: > "$OUT/changed.txt"
while IFS= read -r drv; do
  grep -q '"outputHash"' "$drv" || printf '%s\n' "$drv" >> "$OUT/changed.txt"
done < "$OUT/changed-all.txt"
log "closure: $(wc -l < "$OUT/closure-fixed.txt") drvs, $(wc -l < "$OUT/changed-all.txt") not in the unfixed tree, $(wc -l < "$OUT/changed.txt") of them not fixed-output"
awk -v p="$part" -v n="$parts" '(NR - 1) % n == p - 1' "$OUT/changed.txt" > "$OUT/part.txt"
log "part $part of $parts: $(wc -l < "$OUT/part.txt") derivations"

log "build the test"
nix build --no-link --keep-going "$root_fixed^*" > "$OUT/realise.log" 2>&1
realise=$?
log "realisation exit status $realise"
printf 'derivation\tresult\n' > "$OUT/summary.tsv"
[ "$realise" -eq 0 ] || { echo "realisation failed"; exit 1; }

while IFS= read -r drv; do
  name=${drv##*/}
  name=${name%.drv}
  rlog="$OUT/reports/$name.rebuild"
  nix build --rebuild --keep-failed --no-link "$drv^*" > "$rlog" 2>&1 < /dev/null
  st=$?
  checks=0
  while IFS= read -r p; do
    [ -e "$p.check" ] && checks=1
  done < <(nix-store -q --outputs "$drv" < /dev/null)
  if [ "$st" -eq 0 ] && [ "$checks" -eq 0 ]; then
    printf '%s\treproducible\n' "$name" >> "$OUT/summary.tsv"
  elif [ "$checks" -eq 1 ]; then
    printf '%s\tdiffers\n' "$name" >> "$OUT/summary.tsv"
  else
    printf '%s\tbuild-failed\n' "$name" >> "$OUT/summary.tsv"
  fi
  tail -n 1 "$OUT/summary.tsv"
  rm -rf "${TMPDIR:-/tmp}"/nix-build-* 2> /dev/null
  sudo rm -rf /nix/var/nix/builds/nix-* 2> /dev/null || true
done < "$OUT/part.txt"

echo "== results"
awk -F'\t' 'NR > 1 { c[$2]++ } END { for (k in c) print k, c[k] }' "$OUT/summary.tsv" | sort | tee "$OUT/counts.txt"
! grep -qE 'differs|build-failed' "$OUT/summary.tsv"
