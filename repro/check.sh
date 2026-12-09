#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Rebuild the non-fixed-output derivations of minimal-bootstrap.test and record
# which of them are not bit-for-bit reproducible.
#
# Usage: check.sh SYSTEM PART [SHIPPED-LIST]
#
#   SYSTEM        aarch64-linux or x86_64-linux
#   PART          1, 2 or 3, the third of the dependency depth range to check
#   SHIPPED-LIST  optional list of drv paths to compare the derived list with
#
# Environment:
#   NIXPKGS           nixpkgs checkout (default ../nixpkgs)
#   OUT               output directory (default $PWD/out)
#   LIST_ONLY=1       only derive the list, build nothing
#   DIFFOSCOPE_BUDGET seconds of diffoscope time this part may use (7200)
#
# The outputs of a differing derivation are kept by Nix as <output>.check and
# compared with the original by diffoscope.  The report of each comparison is
# capped at 2 MB.

set -uo pipefail

system=${1:?system}
part=${2:?part}
shipped=${3:-}
nixpkgs=${NIXPKGS:-../nixpkgs}
out=${OUT:-$PWD/out}
diffoscope_budget=${DIFFOSCOPE_BUDGET:-7200}
diffoscope=

mkdir -p "$out/reports"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cd "$nixpkgs" || exit 1

echo "== $system part $part"
root=$(nix-instantiate --quiet --argstr system "$system" -A minimal-bootstrap.test) || exit 1
mapfile -t all < <(nix-store -qR "$root" | grep '\.drv$' | sort -u)
echo "${#all[@]} drv paths in the closure of $root"

# Fixed-output derivations only download a source, so they are not rebuilt.
# Their .drv file names the hash of the source in the outputHash field.
: > "$tmp/nonfixed.txt"
for drv in "${all[@]}"; do
  grep -q '"outputHash"' "$drv" || printf '%s\n' "$drv" >> "$tmp/nonfixed.txt"
done
echo "$(wc -l < "$tmp/nonfixed.txt") non-fixed-output derivations"

# The references of a .drv file are its input derivations and input sources.
: > "$tmp/edges.tsv"
while IFS= read -r drv; do
  for ref in $(nix-store -q --references "$drv" < /dev/null); do
    case "$ref" in
      *.drv) printf '%s\t%s\n' "$drv" "$ref" >> "$tmp/edges.tsv" ;;
    esac
  done
done < "$tmp/nonfixed.txt"

cp "$tmp/nonfixed.txt" "$out/$system-drvs.txt"
if [ -n "$shipped" ] && [ -f "$shipped" ]; then
  if diff -q <(sort "$shipped") <(sort "$tmp/nonfixed.txt") > /dev/null; then
    echo "the derived list matches $shipped"
  else
    echo "::warning::the derived list differs from $shipped"
    diff <(sort "$shipped") <(sort "$tmp/nonfixed.txt") | head -40 || true
  fi
fi

# Give each derivation the length of the longest chain of non-fixed-output
# dependencies below it.  A dependency then has a strictly smaller depth, so
# ordering by depth is a topological order with dependencies first.
awk -F'\t' '
  NR == FNR { n++; drv[n] = $1; idx[$1] = n; dep[$1] = ""; next }
  ($1 in idx) && ($2 in idx) { dep[$1] = dep[$1] " " $2 }
  END {
    for (i = 1; i <= n; i++) d[i] = 0
    for (iter = 0; iter < 1000; iter++) {
      changed = 0
      for (i = 1; i <= n; i++) {
        a = drv[i]; m = d[i]; k = split(dep[a], arr, " ")
        for (j = 1; j <= k; j++) {
          b = arr[j]
          if (d[idx[b]] + 1 > m) m = d[idx[b]] + 1
        }
        if (m != d[i]) { d[i] = m; changed = 1 }
      }
      if (!changed) break
    }
    for (i = 1; i <= n; i++) print d[i], drv[i]
  }
' "$tmp/nonfixed.txt" "$tmp/edges.tsv" |
  LC_ALL=C sort -s -n -k1,1 > "$tmp/depth.txt"

# The stage boundaries are the C compiler of the chain and glibc.  Part 1 is
# stage0, Mes, TinyCC, musl and the tools built with TinyCC.  Part 2 is the
# chain of GCCs on musl and the tools built with it.  Part 3 is glibc, the GCC
# on glibc and the tests.
d1=$(awk '$2 ~ /-gcc-4\.(6\.4|7\.4-unstable-2013-05-07)\.drv$/ { print $1 }' \
  "$tmp/depth.txt" | sort -n | head -1)
d2=$(awk '$2 ~ /-glibc-2\.44\.drv$/ { print $1 }' "$tmp/depth.txt" |
  sort -n | head -1)
[ -n "$d1" ] || { echo "no gcc-4.6.4 or gcc-4.7.4 derivation"; exit 1; }
[ -n "$d2" ] || { echo "no glibc-2.44 derivation"; exit 1; }
echo "stage boundaries: gcc=$d1 glibc=$d2"

case "$part" in
  1) lo=0; hi=$d1 ;;
  2) lo=$d1; hi=$d2 ;;
  3) lo=$d2; hi=1000000 ;;
  *) echo "part must be 1, 2 or 3"; exit 1 ;;
esac
awk -v lo="$lo" -v hi="$hi" '$1 >= lo && $1 < hi { print $2 }' \
  "$tmp/depth.txt" > "$tmp/part.txt"
echo "$(wc -l < "$tmp/part.txt") derivations in part $part (depth $lo to $((hi - 1)))"

if [ "${LIST_ONLY:-0}" = 1 ]; then
  cat "$tmp/part.txt"
  exit 0
fi

# Make every baseline output valid before the check: substitute what the binary
# cache has and build what it lacks.  A later --rebuild then compares against
# this build, which is the run's build whenever the cache holds it.
nix build --no-link --keep-going "$root^*" > "$out/realise.log" 2>&1
echo "== realisation of the test exited with $?"

# diffoscope interprets the two directories of a differing derivation.
if diffoscope_out=$(nix build --no-link --print-out-paths -f . diffoscope \
      2>> "$out/diffoscope-build.log"); then
  diffoscope="$(tail -n 1 <<< "$diffoscope_out")/bin/diffoscope"
  [ -x "$diffoscope" ] || diffoscope=
fi
echo "diffoscope: ${diffoscope:-unavailable}"

printf 'derivation\tresult\tfirst difference\n' > "$out/summary.tsv"

check_one() {
  local drv=$1 name log st p result first differs report t0
  name=${drv##*/}
  name=${name%.drv}
  log="$out/reports/$name.log"
  : > "$log"
  echo "== $name"

  # The baseline: substitute the output if it is not valid, else build it.
  nix build --no-link --keep-going "$drv^*" >> "$log" 2>&1 < /dev/null
  if [ $? -ne 0 ]; then
    nix log "$drv" < /dev/null 2> /dev/null | tail -n 100 > "$log.build" || true
    printf '%s\tbuild-failed\t%s\n' "$name" \
      "$(grep -m1 -i -E 'error' "$log" | cut -c1-250)" >> "$out/summary.tsv"
    return
  fi

  mapfile -t outs < <(nix-store -q --outputs "$drv" < /dev/null)

  nix build --rebuild --keep-failed --no-link "$drv^*" > "$log.rebuild" 2>&1 < /dev/null
  st=$?
  differs=0
  for p in "${outs[@]}"; do [ -e "$p.check" ] && differs=1; done

  if [ "$st" -eq 0 ] && [ "$differs" -eq 0 ]; then
    printf '%s\treproducible\t\n' "$name" >> "$out/summary.tsv"
    return
  fi
  if [ "$differs" -eq 0 ] &&
     ! grep -qE 'may not be deterministic|output .* differs' "$log.rebuild"; then
    nix log "$drv" < /dev/null 2> /dev/null | tail -n 100 > "$log.build" || true
    printf '%s\tbuild-failed\t%s\n' "$name" \
      "$(grep -m1 -i -E 'error' "$log.rebuild" | cut -c1-250)" >> "$out/summary.tsv"
    return
  fi

  first=
  for p in "${outs[@]}"; do
    [ -e "$p.check" ] || continue
    if [ -n "$diffoscope" ] && [ "$diffoscope_budget" -gt 0 ]; then
      report="$out/reports/$name.$(basename "$p").diffoscope.txt"
      t0=$(date +%s)
      timeout 1800 "$diffoscope" --text "$report" --max-report-size 2000000 \
        "$p" "$p.check" \
        > "$out/reports/$name.$(basename "$p").diffoscope.log" 2>&1 || true
      diffoscope_budget=$((diffoscope_budget - $(date +%s) + t0))
      [ -n "$first" ] ||
        first=$(grep -m1 -E -- '--- .*\.check' "$report" |
          sed 's/^[^/]*//' | cut -c1-250)
      [ -n "$first" ] ||
        first=$(grep -m1 -E '^[-+]{3} ' "$report" | cut -c1-250)
    fi
    [ -n "$first" ] ||
      first=$(diff -rq "$p" "$p.check" 2> /dev/null | head -1 | cut -c1-250)
  done
  [ -n "$first" ] ||
    first=$(grep -m1 -E 'may not be deterministic' "$log.rebuild" | cut -c1-250)
  first=${first//$'\t'/ }
  printf '%s\tdiffers\t%s\n' "$name" "$first" >> "$out/summary.tsv"
}

while IFS= read -r drv; do
  check_one "$drv"
  # --keep-failed keeps the build directories of a differing derivation; they
  # are not needed once the log and the .check outputs are kept.
  rm -rf "${TMPDIR:-/tmp}"/nix-build-* 2> /dev/null
  sudo rm -rf /nix/var/nix/builds/nix-* 2> /dev/null || true
done < "$tmp/part.txt"

echo "== results"
awk -F'\t' 'NR > 1 { c[$2]++ } END { for (k in c) print k, c[k] }' \
  "$out/summary.tsv" | sort
