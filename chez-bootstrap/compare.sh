#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Compares the chez built from rktboot boot files (./new) with the chez built
# from the shipped boot/pb files (./old), and the pb boot files that each of
# them makes with the shipped ones.  Fails at the end if anything differs.
set -euo pipefail
mkdir -p logs/pb
status=0

nix-build ./old -A chez -o result-old-chez 2>&1 | tee logs/old-chez.log
find result-old-chez/ -name '*.boot' -exec shasum -a 256 {} + | tee logs/old-chez-boot-sha256.txt
for f in $(cd result-chez && find . -name '*.boot'); do
  if cmp "result-old-chez/$f" "result-chez/$f"; then
    echo "same: installed $f" | tee -a logs/compare.txt
  else
    echo "differs: installed $f" | tee -a logs/compare.txt
    status=1
  fi
done
diff -r result-old-chez/ result-chez/ > logs/installed.diff 2>&1 || true

shipped=$(nix-build ./new -A chez.src --no-out-link)/boot/pb
for tree in new old; do
  nix-build chez-bootstrap/pb.nix --arg nixpkgs "./$tree" -o "result-pb-$tree" 2>&1 |
    tee "logs/pb-$tree.log"
  cp -r "result-pb-$tree/pb" "logs/pb/$tree"
  for f in $(cd "$shipped" && ls); do
    if cmp "$shipped/$f" "result-pb-$tree/pb/$f"; then
      echo "same: pb $f from $tree and shipped" | tee -a logs/compare.txt
    else
      echo "differs: pb $f from $tree and shipped" | tee -a logs/compare.txt
      status=1
    fi
  done
done
cp -r "$shipped" logs/pb/shipped
for f in $(cd "$shipped" && ls); do
  if cmp result-pb-new/pb/"$f" result-pb-old/pb/"$f"; then
    echo "same: pb $f from new and old" | tee -a logs/compare.txt
  else
    echo "differs: pb $f from new and old" | tee -a logs/compare.txt
  fi
done
exit "$status"
