#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Compares the boot files of the chez built from rktboot boot files (./new)
# with those of the chez built from the shipped boot/pb files (./old), and
# the pb boot files that each of them makes with the shipped ones.  A second
# build of the old ones ("old2") shows how far a rebuild of the same thing
# differs.  Files are compared byte for byte and with $fasl-file-equal?.
# Fails if new and old differ where old and old2 do not.
set -euo pipefail
mkdir -p logs/pb
scheme="$PWD/result-chez/bin/scheme"
status=0

# Prints and records "same" or "differs" for each pair of files, and returns
# 1 if the fasl comparison differs
compare() {
  local result=0
  if cmp -s "$1" "$2"; then
    echo "bytes same: $1 $2" | tee -a logs/compare.txt
  else
    echo "bytes differ: $1 $2" | tee -a logs/compare.txt
  fi
  "$scheme" --script chez-bootstrap/fasl-equal.ss "$1" "$2" |
    tee -a logs/compare.txt || result=1
  return "$result"
}

nix-build ./old -A chez -o result-old-chez 2>&1 | tee logs/old-chez.log
nix-build chez-bootstrap/pb.nix --arg nixpkgs ./old --arg pb false --argstr salt 2 \
  -o result-old2-chez 2>&1 | tee logs/old2-chez.log
for tree in new old old2; do
  nix-build chez-bootstrap/pb.nix --arg nixpkgs "./${tree%2}" --argstr salt "$tree" \
    -o "result-pb-$tree" 2>&1 | tee "logs/pb-$tree.log"
  cp -r "result-pb-$tree/pb" "logs/pb/$tree"
done
shipped=$(nix-build ./new -A chez.src --no-out-link)/boot/pb
cp -r "$shipped" logs/pb/shipped

for f in $(cd result-chez && find lib -name '*.boot' ! -name 'scheme-script.boot'); do
  compare "result-old-chez/$f" "result-old2-chez/$f" && control=0 || control=1
  if ! compare "result-old-chez/$f" "result-chez/$f" && [ "$control" -eq 0 ]; then
    status=1
  fi
done
for f in petite.boot scheme.boot; do
  compare "result-pb-old/pb/$f" "result-pb-old2/pb/$f" && control=0 || control=1
  if ! compare "result-pb-old/pb/$f" "result-pb-new/pb/$f" && [ "$control" -eq 0 ]; then
    status=1
  fi
  for tree in new old old2; do
    compare "$shipped/$f" "result-pb-$tree/pb/$f" || true
  done
done
for path in "$shipped"/*; do
  f=${path##*/}
  case $f in *.boot) continue ;; esac
  for tree in new old; do
    if cmp "$shipped/$f" "result-pb-$tree/pb/$f"; then
      echo "bytes same: shipped $f and $tree" | tee -a logs/compare.txt
    else
      echo "bytes differ: shipped $f and $tree" | tee -a logs/compare.txt
      status=1
    fi
  done
done
exit "$status"
