#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: bash.sh FIXED-NIXPKGS BASE-NIXPKGS
#
# Build the fixed minimal-bootstrap.bash, rebuild it idle and under load with a
# different core count, then compare it with the unfixed bash built on this
# runner, where the probe picks its normal value.
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
. "$here/lib.sh"
fixed=$(readlink -f "$1")
base=$(readlink -f "$2")
OUT=${OUT:-$PWD/out}
mkdir -p "$OUT"
nproc | tee "$OUT/nproc"

fixed_out=$(nix build -L --no-link --print-out-paths -f "$fixed" minimal-bootstrap.bash 2> "$OUT/fixed-build.log")
echo "fixed $fixed_out" | tee -a "$OUT/summary.txt"

status=0
rebuild "$fixed" minimal-bootstrap.bash fixed-rebuild-idle --cores 4 || status=1
start_load 32
rebuild "$fixed" minimal-bootstrap.bash fixed-rebuild-load --cores 1 || status=1
stop_load
rebuild "$fixed" minimal-bootstrap.bash fixed-rebuild-idle-2 --cores 2 || status=1

base_out=$(nix build -L --no-link --print-out-paths -f "$base" minimal-bootstrap.bash 2> "$OUT/base-build.log")
echo "base $base_out" | tee -a "$OUT/summary.txt"

# The store paths differ in their hash only, which has the same length in
# every reference, so a byte-wise comparison after the replacement shows any
# other difference.
norm=$(mktemp -d)
cp -r "$fixed_out" "$norm/fixed"
cp -r "$base_out" "$norm/base"
chmod -R u+w "$norm"
fixed_hash=$(basename "$fixed_out" | cut -c1-32)
base_hash=$(basename "$base_out" | cut -c1-32)
grep -rlF "$fixed_hash" "$norm/fixed" | xargs -r env LC_ALL=C sed -i "s|$fixed_hash|$base_hash|g" || true
if diff -r "$norm/fixed" "$norm/base" > "$OUT/fixed-vs-base.diff" 2>&1; then
  echo "fixed-vs-base: identical after replacing the output hash" | tee -a "$OUT/summary.txt"
else
  echo "fixed-vs-base: DIFFERENT" | tee -a "$OUT/summary.txt"
  status=1
fi

# The value the compiled code uses, as the immediate compared in here_document_to_fd
for which in fixed base; do
  out=$fixed_out
  [ "$which" = base ] && out=$base_out
  objdump -d --no-show-raw-insn --line-numbers "$out/bin/bash" \
    | awk '/redir.c:454/ { getline; getline; print; exit }' \
    | sed "s|^|$which here_document_to_fd: |" | tee -a "$OUT/summary.txt"
done
exit "$status"
