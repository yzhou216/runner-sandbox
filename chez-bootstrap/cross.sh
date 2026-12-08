#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Cross-compiles chez for aarch64-linux from ./new and ./old, runs both with
# QEMU, and compares their boot files with the native new chez.
set -euo pipefail
mkdir -p logs
attr=pkgsCross.aarch64-multiplatform.chez

for tree in new old; do
  start=$(date +%s)
  nix-build "./$tree" -A "$attr" -o "result-cross-$tree" 2>&1 | tee "logs/cross-$tree.log"
  echo "$tree $attr built in $((($(date +%s) - start) / 60)) minutes" | tee -a logs/times.txt
  grep -aE 'Configuring for|via pb|Writing .*\.boot' "logs/cross-$tree.log" |
    tee "logs/cross-$tree-configure.txt"
  "result-cross-$tree/bin/scheme" --version 2>&1 | tee "logs/cross-$tree-version.txt"
  printf '%s\n' '(import (chezscheme))' \
    '(define (fib n) (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))' \
    '(printf "~a~%" (fib 25))' > logs/fib25.ss
  "result-cross-$tree/bin/scheme" --script logs/fib25.ss | tee "logs/cross-$tree-fib.txt"
  [ "$(cat "logs/cross-$tree-fib.txt")" = 75025 ]
done

scheme=$(nix-build ./new -A chez --no-out-link)/bin/scheme
for f in petite.boot scheme.boot; do
  p=lib/csv10.4.1/tarm64le/$f
  "$scheme" --script chez-bootstrap/fasl-equal.ss "result-cross-old/$p" "result-cross-new/$p" |
    tee -a logs/compare.txt || true
done
