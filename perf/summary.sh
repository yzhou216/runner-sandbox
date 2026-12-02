#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Prints, for each phase of phases.tsv in DIR, the count, median, 90th
# percentile, and largest of each logged time (microseconds) in cinq.log
#
# Usage: summary.sh DIR, with gawk on PATH
set -euo pipefail
dir=$1
for phase in idle typing play playtyping; do
  b=$(gawk -F'\t' -v p="$phase-begin" '$1 == p { print $2 }' "$dir/phases.tsv")
  e=$(gawk -F'\t' -v p="$phase-end" '$1 == p { print $2 }' "$dir/phases.tsv")
  echo "== $phase"
  gawk -v b="$b" -v e="$e" '
    $1 == "T" && $2 >= b && $2 <= e {
      name = $3; if (name ~ /^update:/) { name = "update" }
      n[name]++; v[name, n[name]] = $4; sum[name] += $4
    }
    END {
      for (k in n) {
        m = n[k]; p90 = int(m * 0.9); if (p90 < 1) p90 = 1; for (i = 1; i <= m; i++) a[i] = v[k, i]
        asort(a)
        printf "%-10s n=%-5d median=%-7d p90=%-7d max=%-7d total_ms=%.0f\n", k, m, a[int((m + 1) / 2)], a[p90], a[m], sum[k] / 1000
        delete a
      }
    }' "$dir/cinq.log" | sort
done
