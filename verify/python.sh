#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: python.sh NIXPKGS LABEL [BASE-NIXPKGS]
#
# Build minimal-bootstrap.python, rebuild it twice with a pause between the
# builds, print its build information, and with BASE-NIXPKGS compare it with
# the unfixed Python.  Exits non-zero when a rebuild differs.
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
. "$here/lib.sh"
nixpkgs=$(readlink -f "$1")
label=$2
base=${3:+$(readlink -f "$3")}
OUT=${OUT:-$PWD/out}
mkdir -p "$OUT"

out=$(nix build -L --no-link --print-out-paths -f "$nixpkgs" minimal-bootstrap.python 2> "$OUT/$label-build.log")
echo "$label: $out" | tee -a "$OUT/summary.txt"
"$out/bin/python3" -c 'import sys; print(sys.version)' | tee -a "$OUT/summary.txt"
status=0
sleep 90
rebuild "$nixpkgs" minimal-bootstrap.python "$label-rebuild-1" --cores 1 || status=1
sleep 90
rebuild "$nixpkgs" minimal-bootstrap.python "$label-rebuild-2" --cores 4 || status=1

if [ -n "$base" ]; then
  # The unfixed build embeds the time it ran, so two builds of it differ
  base_out=$(nix build -L --no-link --print-out-paths -f "$base" minimal-bootstrap.python 2> "$OUT/$label-base-build.log")
  echo "$label base: $base_out" | tee -a "$OUT/summary.txt"
  "$base_out/bin/python3" -c 'import sys; print(sys.version)' | tee -a "$OUT/summary.txt"
  sleep 90
  base_status=0
  rebuild "$base" minimal-bootstrap.python "$label-base-rebuild" || base_status=$?
  echo "$label base rebuild exit status $base_status (non-zero expected)" | tee -a "$OUT/summary.txt"

  norm=$(mktemp -d)
  cp -r "$out" "$norm/fixed"
  cp -r "$base_out" "$norm/base"
  chmod -R u+w "$norm"
  fixed_hash=$(basename "$out" | cut -c1-32)
  base_hash=$(basename "$base_out" | cut -c1-32)
  grep -rlF "$fixed_hash" "$norm/fixed" | xargs -r env LC_ALL=C sed -i "s|$fixed_hash|$base_hash|g" || true
  diff -rq "$norm/fixed" "$norm/base" | tee "$OUT/fixed-vs-base.txt" || true
  cmp -l "$norm/fixed/bin/python3.14" "$norm/base/bin/python3.14" | wc -l | sed 's/^/differing bytes in bin\/python3.14: /' | tee -a "$OUT/summary.txt"
  strings -a "$out/bin/python3.14" | grep -E '^[A-Z][a-z]{2} [ 0-9][0-9] [0-9]{4}$|^[0-9]{2}:[0-9]{2}:[0-9]{2}$' | sed 's/^/fixed date string: /' | tee -a "$OUT/summary.txt"
  strings -a "$base_out/bin/python3.14" | grep -E '^[A-Z][a-z]{2} [ 0-9][0-9] [0-9]{4}$|^[0-9]{2}:[0-9]{2}:[0-9]{2}$' | sed 's/^/base date string: /' | tee -a "$OUT/summary.txt"
fi
exit "$status"
