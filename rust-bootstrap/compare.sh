#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Diverse double compilation: compares the outputs of two attributes of
# rust-bootstrap/default.nix, the same rustc built with two different
# bootstrap compilers.  Their store paths differ, so the hash parts of the
# first attribute's output paths are replaced with those of the second before
# comparing.  Lists the files that still differ and runs diffoscope on the
# first few of them.
#
# Usage: compare.sh <attribute> <attribute>
set -euo pipefail

# Output paths sorted by name, such as rustc-1.100.0-doc
outputs_of() {
  nix-store -q --outputs "$(nix-instantiate rust-bootstrap --arg nixpkgs ./nixpkgs -A "$1")" |
    while read -r path; do echo "${path#/nix/store/*-} $path"; done | sort | cut -d' ' -f2
}
mapfile -t a < <(outputs_of "$1")
mapfile -t b < <(outputs_of "$2")
nix-store --realise "${a[@]}" "${b[@]}" > /dev/null

# Same output names in the same order
script=
for i in "${!a[@]}"; do
  [ "${a[i]#*-}" = "${b[i]#*-}" ] || { echo "outputs differ: ${a[i]} ${b[i]}"; exit 1; }
  ha=$(basename "${a[i]}" | cut -c1-32)
  hb=$(basename "${b[i]}" | cut -c1-32)
  script+="s/$ha/$hb/g;"
done

mkdir -p logs
status=0
for i in "${!a[@]}"; do
  na=$(nix-store --dump "${a[i]}" | LC_ALL=C sed "$script" | sha256sum | cut -d' ' -f1)
  nb=$(nix-store --dump "${b[i]}" | sha256sum | cut -d' ' -f1)
  if [ "$na" = "$nb" ]; then
    echo "identical: ${a[i]} ${b[i]} (NAR sha256 $nb after rewriting)"
    continue
  fi
  status=1
  echo "different: ${a[i]} ${b[i]}"
  (cd "${a[i]}" && find . -type f | sort) | while read -r f; do
    if [ ! -f "${b[i]}/$f" ]; then
      echo "only in ${a[i]}: $f"
    elif ! LC_ALL=C sed "$script" "${a[i]}/$f" | cmp -s - "${b[i]}/$f"; then
      echo "$f"
    fi
  done | tee -a logs/different-files.txt
  (cd "${b[i]}" && find . -type f | sort) | while read -r f; do
    [ -f "${a[i]}/$f" ] || echo "only in ${b[i]}: $f"
  done | tee -a logs/different-files.txt
done

if [ "$status" != 0 ]; then
  diffoscope=$(nix-build ./nixpkgs -A diffoscopeMinimal --no-out-link)/bin/diffoscope
  grep -v '^only in ' logs/different-files.txt | head -5 | while read -r f; do
    for i in "${!a[@]}"; do
      [ -f "${a[i]}/$f" ] || continue
      LC_ALL=C sed "$script" "${a[i]}/$f" > rewritten
      "$diffoscope" --max-report-size 2000000 rewritten "${b[i]}/$f" \
        > "logs/diffoscope-$(basename "$f").txt" || [ "$?" = 1 ]
      rm rewritten
    done
  done
fi
exit "$status"
