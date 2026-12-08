#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds racket-bc and chez with boot files from rktboot in the Nixpkgs tree
# ./new, checks chez, and builds the attributes given as arguments with it.
set -euo pipefail
mkdir -p logs

minutes() {
  echo "$1 built in $((($(date +%s) - $2) / 60)) minutes" | tee -a logs/times.txt
}

start=$(date +%s)
nix-build ./new -A racket-bc -o result-racket-bc 2>&1 | tee logs/racket-bc.log
minutes racket-bc "$start"
result-racket-bc/bin/racket -e '(displayln (banner))' | tee logs/racket-bc-banner.txt

start=$(date +%s)
nix-build ./new -A chez -o result-chez 2>&1 | tee logs/chez.log
minutes chez "$start"

# The build must not create boot files via pb
grep -E 'Configuring for|via pb' logs/chez.log | tee logs/chez-configure.txt
if grep -q 'via pb' logs/chez.log; then
  echo "chez still builds from the pb boot files"
  exit 1
fi

result-chez/bin/scheme --version 2>&1 | tee logs/chez-version.txt
cat > logs/fib.ss <<'EOF'
(import (chezscheme))
(define (fib n) (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))
(printf "~a ~a~%" (fib 30) (fold-left + 0 (iota 101)))
EOF
result-chez/bin/scheme --script logs/fib.ss | tee logs/fib.txt
[ "$(cat logs/fib.txt)" = "832040 5050" ]
find result-chez/ -name '*.boot' -exec shasum -a 256 {} + | tee logs/chez-boot-sha256.txt

start=$(date +%s)
nix-build ./new --keep-going -o result-extra -A chez.tests.version "$@" 2>&1 |
  tee logs/extra.log
minutes "chez.tests.version $*" "$start"
for out in result*; do
  echo "$out -> $(readlink "$out")"
done | tee logs/results.txt
