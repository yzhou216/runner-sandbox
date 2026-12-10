#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Rebuild the given derivations once more and compare the result with the stored
# output using diffoscope.  Used for the parts that the first run could not
# finish, and for the derivations that the first run found non-reproducible but
# could not compare on aarch64 (diffoscope did not build there).
#
# Usage: rebuild.sh SYSTEM SELECTOR
#
#   SYSTEM    aarch64-linux
#   SELECTOR  a file holding drv paths, one per line, or a depth part 1, 2, 3
#
# Environment:
#   NIXPKGS           nixpkgs checkout (default ../nixpkgs)
#   OUT               output directory (default $PWD/out)

set -uo pipefail

system=${1:?system}
selector=${2:?selector}
nixpkgs=${NIXPKGS:-../nixpkgs}
out=${OUT:-$PWD/out}
diffoscope_budget=${DIFFOSCOPE_BUDGET:-7200}

mkdir -p "$out/reports"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cd "$nixpkgs" || exit 1
echo "== $system $selector"

if [ -f "$selector" ]; then
  cp "$selector" "$tmp/part.txt"
else
  root=$(nix-instantiate --quiet --argstr system "$system" -A minimal-bootstrap.test) || exit 1
  mapfile -t all < <(nix-store -qR "$root" | grep '\.drv$' | sort -u)
  : > "$tmp/nonfixed.txt"
  for drv in "${all[@]}"; do
    grep -q '"outputHash"' "$drv" || printf '%s\n' "$drv" >> "$tmp/nonfixed.txt"
  done
  : > "$tmp/edges.tsv"
  while IFS= read -r drv; do
    for ref in $(nix-store -q --references "$drv" < /dev/null); do
      case "$ref" in
        *.drv) printf '%s\t%s\n' "$drv" "$ref" >> "$tmp/edges.tsv" ;;
      esac
    done
  done < "$tmp/nonfixed.txt"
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
  d1=$(awk '$2 ~ /-gcc-4\.(6\.4|7\.4-unstable-2013-05-07)\.drv$/ { print $1 }' \
    "$tmp/depth.txt" | sort -n | head -1)
  d2=$(awk '$2 ~ /-glibc-2\.44\.drv$/ { print $1 }' "$tmp/depth.txt" |
    sort -n | head -1)
  case "$selector" in
    1) lo=0; hi=$d1 ;;
    2) lo=$d1; hi=$d2 ;;
    3) lo=$d2; hi=1000000 ;;
    *) echo "selector must be a file or 1, 2, 3"; exit 1 ;;
  esac
  awk -v lo="$lo" -v hi="$hi" '$1 >= lo && $1 < hi { print $2 }' \
    "$tmp/depth.txt" > "$tmp/part.txt"
fi
echo "$(wc -l < "$tmp/part.txt") derivations"

# The aarch64 build of diffoscope with its optional tools fails in libhwy's
# tests on this runner, so build it without the optional tools.  It keeps
# binutils, file, python and the archive tools, which cover these outputs.
if diffoscope_out=$(nix build --no-link --print-out-paths --impure --expr \
      "let pkgs = import $PWD {}; in pkgs.diffoscope.override { enableBloat = false; }" \
      2>> "$out/diffoscope-build.log"); then
  diffoscope="$(tail -n 1 <<< "$diffoscope_out")/bin/diffoscope"
  [ -x "$diffoscope" ] || diffoscope=
fi
echo "diffoscope: ${diffoscope:-unavailable}"

printf 'derivation\tresult\tfirst difference\n' > "$out/summary.tsv"

check_one() {
  local drv=$1 name log st p first differs report t0
  name=${drv##*/}
  name=${name%.drv}
  log="$out/reports/$name.log"
  : > "$log"
  echo "== $name"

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
    # The reports are kept; the copy of the output is not needed any more.
    rm -rf "$p.check"
  done
  [ -n "$first" ] ||
    first=$(grep -m1 -E 'may not be deterministic' "$log.rebuild" | cut -c1-250)
  first=${first//$'\t'/ }
  printf '%s\tdiffers\t%s\n' "$name" "$first" >> "$out/summary.tsv"
}

while IFS= read -r drv; do
  [ -n "$drv" ] || continue
  check_one "$drv"
  rm -rf "${TMPDIR:-/tmp}"/nix-build-* 2> /dev/null
  sudo rm -rf /nix/var/nix/builds/nix-* 2> /dev/null || true
done < "$tmp/part.txt"

echo "== results"
awk -F'\t' 'NR > 1 { c[$2]++ } END { for (k in c) print k, c[k] }' \
  "$out/summary.tsv" | sort
