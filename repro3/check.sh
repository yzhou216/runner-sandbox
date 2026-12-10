#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Rebuild-check the derivations in a list on aarch64-linux and describe each
# difference with tools that come with the runner.  No diffoscope: the aarch64
# build of diffoscope is hours of dependencies on this runner.
#
# Usage: check.sh SYSTEM LIST
#
# Environment:
#   NIXPKGS           nixpkgs checkout (default ../nixpkgs)
#   OUT               output directory (default $PWD/out)
#   ANALYSIS_BUDGET   seconds of per-file analysis per output (default 1800)
#   MAX_FILES         differing files analysed per output (default 30)

set -uo pipefail

system=${1:?system}
list=${2:?list}
nixpkgs=${NIXPKGS:-../nixpkgs}
out=${OUT:-$PWD/out}
analysis_budget=${ANALYSIS_BUDGET:-1800}
max_files=${MAX_FILES:-30}

mkdir -p "$out/reports"
cd "$nixpkgs" || exit 1
echo "== $system $(wc -l < "$list") derivations"
# The lists hold drv paths, which the store has only after an instantiation of
# the test attribute.  The binary cache holds outputs, not drv files.
nix-instantiate --quiet --argstr system "$system" -A minimal-bootstrap.test \
  > /dev/null || exit 1
while IFS= read -r drv; do
  [ -n "$drv" ] || continue
  [ -f "$drv" ] || { echo "missing drv after instantiation: $drv"; exit 1; }
done < "$list"
printf 'derivation\tresult\tfirst difference\n' > "$out/summary.tsv"

analyze() {
  local a=$1 b=$2 report=$3
  {
    echo "-- file"
    file -b "$a" || true
    if file -b "$a" | grep -q ELF; then
      echo "-- readelf -n"
      diff -u <(readelf -n "$a" 2>&1) <(readelf -n "$b" 2>&1) | head -40 || true
      echo "-- readelf -S"
      diff -u <(readelf -S "$a" 2>&1) <(readelf -S "$b" 2>&1) | head -40 || true
      echo "-- objdump -d"
      diff -u <(objdump -d "$a" 2>&1 | tail -n +2) \
        <(objdump -d "$b" 2>&1 | tail -n +2) | head -50 || true
    fi
    if file -b "$a" | grep -q 'ar archive'; then
      echo "-- nm --print-armap"
      diff -u <(nm --print-armap "$a" 2>&1) <(nm --print-armap "$b" 2>&1) |
        head -40 || true
    fi
    echo "-- cmp -l"
    cmp -l "$a" "$b" 2>&1 | head -20 || true
  } > "$report" 2>&1
  local first
  first=$(grep -m1 -E '^[-+] *Build ID' "$report")
  if [ -z "$first" ]; then
    first=$(awk '
      /^-- / { next }
      /^[-+]{3} / { next }
      /^[-+][ \t]*$/ { next }
      /^[-+].*file format/ { next }
      /^[-+]/ { print; exit }
    ' "$report")
  fi
  if [ -z "$first" ]; then
    first=$(grep -m1 -E '^ *[0-9]+ ' "$report")
  fi
  printf '%s\n' "$first"
}

check_one() {
  local drv=$1 name log st p report dir first line a b rel budget files
  local out_first start
  name=${drv##*/}
  name=${name%.drv}
  dir="$out/reports/$name"
  log="$dir/rebuild.log"
  mkdir -p "$dir"
  echo "== $name"

  nix build --no-link --keep-going "$drv^*" > "$dir/baseline.log" 2>&1 < /dev/null
  if [ $? -ne 0 ]; then
    nix log "$drv" < /dev/null 2> /dev/null | tail -n 100 > "$dir/build.log" || true
    printf '%s\tbuild-failed\t%s\n' "$name" \
      "$(grep -m1 -i -E 'error' "$dir/baseline.log" | cut -c1-250)" \
      >> "$out/summary.tsv"
    return
  fi
  mapfile -t outs < <(nix-store -q --outputs "$drv" < /dev/null)

  nix build --rebuild --keep-failed --no-link "$drv^*" > "$log" 2>&1 < /dev/null
  st=$?
  local differs=0
  for p in "${outs[@]}"; do [ -e "$p.check" ] && differs=1; done
  if [ "$st" -eq 0 ] && [ "$differs" -eq 0 ]; then
    printf '%s\treproducible\t\n' "$name" >> "$out/summary.tsv"
    return
  fi
  if [ "$differs" -eq 0 ] &&
     ! grep -qE 'may not be deterministic|output .* differs' "$log"; then
    nix log "$drv" < /dev/null 2> /dev/null | tail -n 100 > "$dir/build.log" || true
    printf '%s\tbuild-failed\t%s\n' "$name" \
      "$(grep -m1 -i -E 'error' "$log" | cut -c1-250)" >> "$out/summary.tsv"
    return
  fi

  first=
  for p in "${outs[@]}"; do
    [ -e "$p.check" ] || continue
    diff -rq "$p" "$p.check" > "$dir/$(basename "$p").diff-rq.txt" 2>&1 || true
    budget=$analysis_budget
    files=0
    while IFS= read -r line; do
      case "$line" in
        "Files "*" and "*" differ")
          [ "$budget" -gt 0 ] || continue
          [ "$files" -lt "$max_files" ] || continue
          a=${line#Files }
          a=${a%% and *}
          b=${line##* and }
          b=${b% differ}
          rel=${a#"$p"/}
          report="$dir/$(basename "$p").$(printf '%s' "$rel" | tr '/' '_').txt"
          files=$((files + 1))
          start=$(date +%s)
          out_first=$(analyze "$a" "$b" "$report")
          budget=$((budget - $(date +%s) + start))
          [ -n "$first" ] || first="$rel: ${out_first:-(see report)}"
          ;;
        "Only in "*)
          [ -n "$first" ] || first="$line"
          ;;
      esac
    done < "$dir/$(basename "$p").diff-rq.txt"
    rm -rf "$p.check" 2> /dev/null || sudo rm -rf "$p.check"
  done
  [ -n "$first" ] ||
    first=$(grep -m1 -E 'may not be deterministic' "$log" | cut -c1-250)
  first=${first//$'\t'/ }
  printf '%s\tdiffers\t%s\n' "$name" "$first" >> "$out/summary.tsv"
}

while IFS= read -r drv; do
  [ -n "$drv" ] || continue
  check_one "$drv"
  rm -rf "${TMPDIR:-/tmp}"/nix-build-* 2> /dev/null
  sudo rm -rf /nix/var/nix/builds/nix-* 2> /dev/null || true
done < "$list"

echo "== results"
awk -F'\t' 'NR > 1 { c[$2]++ } END { for (k in c) print k, c[k] }' \
  "$out/summary.tsv" | sort
