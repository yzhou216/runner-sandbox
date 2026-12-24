#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs the awk program of the catalog key check of MutopiaProject at
# PROG over the case files with each AWK command given, and compares the
# output with expected.txt.  Usage: awk-cases.sh PROG AWK...
set -o errexit -o nounset -o pipefail
prog=$1
shift
cd "$(dirname -- "$0")/cases"
status=0
for awk in "$@"; do
  # shellcheck disable=SC2086
  if KEYS=$'BachJS\nMozartWA' $awk -f "$prog" a.ly b.ily c.lyi d.ly | LC_ALL=C sort -u >"out.txt" &&
    cmp -- expected.txt out.txt; then
    printf 'SAME %s\n' "$awk"
  else
    printf 'DIFF %s\n' "$awk"
    diff -- expected.txt out.txt || true
    status=1
  fi
  # Empty KEYS: every key unknown, BachJS too
  # shellcheck disable=SC2086
  KEYS= $awk -f "$prog" a.ly | grep -q '"BachJS"' && printf 'EMPTY-KEYS-OK %s\n' "$awk" || { printf 'EMPTY-KEYS-BAD %s\n' "$awk"; status=1; }
done
exit "$status"
