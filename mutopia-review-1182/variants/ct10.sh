#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# ct10: ArtDeToucherLeClavecin without the \combine \null \vspace #10 at line 24 of titling.ily, below the title, above the rule, in bookTitleMarkup
set -o errexit -o nounset -o pipefail
f=ftp/CouperinF/ArtDeToucherLeClavecin/ArtDeToucherLeClavecin-lys/titling.ily
grep -q -P -- '^\s*\\combine \\null \\vspace #10$' <(sed -n '24p' "$f")
sed -i '24d' "$f"
diff -u -- "$SESSION/$f" "$f" || true
test "$(diff -- "$SESSION/$f" "$f" | grep -c '^[<>]')" = 1
