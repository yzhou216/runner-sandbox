#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs diffoscope on the labels of the result directory of compare whose
# names match the extended regular expression LABELS (default: the final
# outputs, debug outputs excluded), and writes diffoscope/<label>.txt.
# Disassembly is left out: the structural dumps name the differing sections.
set -uo pipefail

result=$1
labels=${LABELS:-^final_.*_(out|lib|bin|static|getent)$}
mkdir -p "$result/diffoscope"
for a in "$result"/norm/a/*/; do
  l=$(basename "$a")
  [[ $l =~ $labels ]] || continue
  echo "::group::diffoscope $l"
  timeout 1200 diffoscope --text "$result/diffoscope/$l.txt" \
    --max-report-size 4000000 --max-diff-block-lines 60 --exclude-command '^objdump' \
    "$result/norm/a/$l" "$result/norm/b/$l" > /dev/null 2>&1
  echo "exit $? $(wc -c < "$result/diffoscope/$l.txt") bytes"
  head -n 40 "$result/diffoscope/$l.txt"
  echo "::endgroup::"
done
