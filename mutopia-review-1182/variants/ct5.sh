#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# ct5: ArtDeToucherLeClavecin without the \combine \null \vspace #5 at line 12 of titling.ily, below the composer block, in bookTitleMarkup
set -o errexit -o nounset -o pipefail
f=ftp/CouperinF/ArtDeToucherLeClavecin/ArtDeToucherLeClavecin-lys/titling.ily
grep -q -P -- '^\s*\\combine \\null \\vspace #5$' <(sed -n '12p' "$f")
sed -i '12d' "$f"
diff -u -- "$SESSION/$f" "$f" || true
test "$(diff -- "$SESSION/$f" "$f" | grep -c '^[<>]')" = 1
