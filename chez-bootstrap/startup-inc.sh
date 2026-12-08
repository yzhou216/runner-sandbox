#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Regenerates src/bc/src/startup.inc, the flattened Racket expander that the
# Racket BC build takes from the source tree, with racket-bc from ./new, the
# same way as the "startup.inc" target of src/expander/main.zuo, and compares
# it with the shipped one.
set -euo pipefail
mkdir -p logs work
top=$PWD

start=$(date +%s)
racket=$(nix-build ./new -A racket-bc --no-out-link 2>&1 | tee logs/racket-bc.log | tail -n 1)/bin/racket
echo "racket-bc built in $((($(date +%s) - start) / 60)) minutes" | tee -a logs/times.txt
src=$(nix-build ./new -A racket-bc.src --no-out-link)
tar -xzf "$src" -C work
tree=$(echo "$top"/work/racket-*)
cp "$tree/src/bc/src/startup.inc" logs/startup.inc.shipped
cd "$tree/src/expander"

start=$(date +%s)
# Minimal Racket has no `raco make`, so call its library directly
"$racket" -l racket/base -l compiler/cm \
  -e '(managed-compile-zo "bootstrap-run.rkt")' 2>&1 | tee "$top/logs/expander-make.log"
read=$PWD/read
"$racket" bootstrap-run.rkt \
  -t main.rkt -c "$top/work/cache-src" --depends "$top/work/startup-inc-dep.rktd" \
  ++knot read "$read/api.rkt" ++knot read "$read/primitive-parameter.rkt" \
  ++knot read "$read/readtable-parameter.rkt" ++knot read "$read/readtable.rkt" \
  ++knot read "$read/number.rkt" \
  ++direct linklet ++direct kernel \
  ++disallow make-optional-keyword-procedure \
  --no-global \
  ++global-ok core-forms ++global-ok core-primitives \
  ++global-ok built-in-symbols ++global-ok default-read-handler \
  ++global-ok current-previously-unbound ++global-ok keep-source-locations? \
  ++global-ok rx:path-list ++global-ok load-configure-expand \
  --local-rename -O "$tree" 2>&1 | tee "$top/logs/expander-extract.log"
echo "startup.inc made in $((($(date +%s) - start) / 60)) minutes" | tee -a "$top/logs/times.txt"

cd "$top"
cp "$tree/src/bc/src/startup.inc" logs/startup.inc.new
if cmp logs/startup.inc.shipped logs/startup.inc.new; then
  echo "same: startup.inc" | tee -a logs/compare.txt
else
  echo "differs: startup.inc" | tee -a logs/compare.txt
  diff logs/startup.inc.shipped logs/startup.inc.new > logs/startup.inc.diff || true
  exit 1
fi
