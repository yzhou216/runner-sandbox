#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds racket-minimal from ./new, whose Chez Scheme boot files come from
# racket-bc, checks it, and builds the attributes given as arguments.
set -euo pipefail
mkdir -p logs

minutes() {
  echo "$1 built in $((($(date +%s) - $2) / 60)) minutes" | tee -a logs/times.txt
}

start=$(date +%s)
nix-build ./new -A racket-bc -o result-racket-bc 2>&1 | tee logs/racket-bc.log
minutes racket-bc "$start"

start=$(date +%s)
nix-build ./new -A racket-minimal -o result-racket-minimal 2>&1 | tee logs/racket-minimal.log
minutes racket-minimal "$start"

# The boot files must come from rktboot, not from pb
grep -aE 'Writing .*/(petite|scheme)\.boot|via pb|boot/pb' logs/racket-minimal.log |
  tee logs/racket-minimal-boot.txt
if ! grep -q 'Writing .*/petite\.boot' logs/racket-minimal.log; then
  echo "racket-minimal did not run rktboot"
  exit 1
fi
result-racket-minimal/bin/racket -e '(displayln (banner)) (displayln (system-type (quote vm)))' |
  tee logs/racket-minimal-banner.txt
grep -q chez-scheme logs/racket-minimal-banner.txt

start=$(date +%s)
nix-build ./new --keep-going -o result-extra -A racket-minimal.tests "$@" 2>&1 |
  tee logs/extra.log
minutes "racket-minimal.tests $*" "$start"
for out in result*; do
  echo "$out -> $(readlink "$out")"
done | tee logs/results.txt
