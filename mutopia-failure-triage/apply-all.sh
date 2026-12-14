#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: apply-all.sh TRIAGE
#
# Applies every proposed fix at the root of a checkout of
# MutopiaProject/MutopiaProject, where TRIAGE is this directory: the edits
# that apply before convert-ly to all the failing pieces, the experiments to
# their own pieces, the patches of the tooling, and last the edits that
# apply after convert-ly to their group.

set -o errexit -o nounset -o pipefail

triage=$1
fix() { python3 -I "$triage/fix.py" "$@"; }

mapfile -t all < <(cut -f1 "$triage/groups.tsv")
for group in layout-spacing auto-beam unfold-repeats string-concat old-relative \
  q-variable set-octavation markup-order script-symbols make-moment-crash \
  define-in-expression relative-language lyricsto-lyricmode make-pango \
  removed-callbacks ottava-bar version guile-underscore dotted-pair; do
  fix "$group" "${all[@]}"
done
for group in crash-unset-timing no-page-break misc; do
  mapfile -t pieces <"$triage/lists/$group.txt"
  fix "$group" "${pieces[@]}"
done
for patch in "$triage"/patches/*.diff; do
  patch --strip=1 --forward --input="$patch"
done
mapfile -t pieces <"$triage/lists/deprecated-cresc.txt"
fix deprecated-cresc "${pieces[@]}"
