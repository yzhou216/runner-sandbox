#!/usr/bin/env bash
# Usage: compressed.sh REPORTDIR -- pages with a staff gap under 4.98 ss or a system gap under 7.98 ss
awk -F'\t' 'NR>1 && (($4=="staff" && $6<4.98) || ($4=="system" && $6<7.98)) {
  size = ($1 ~ /-a4-/) ? "a4" : "let"; f = $1; sub(/.*\//, "", f); k = size " " f " " $2
  if ($4 == "staff") { if (!(k in st) || $6 < st[k]) st[k] = $6 } else { if (!(k in sy) || $6 < sy[k]) sy[k] = $6 }
  ks[k] = 1 }
  END { for (k in ks) printf "%s staff=%s system=%s\n", k, (k in st) ? st[k] : "-", (k in sy) ? sy[k] : "-" }' "$1/gaps.tsv" | sort -k1,1 -k2,2 -k3n
