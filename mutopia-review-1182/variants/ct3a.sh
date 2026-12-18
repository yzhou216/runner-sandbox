#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# ct3a: ArtDeToucherLeClavecin without the \combine \null \vspace #3 at line 18 of titling.ily, above the title, in bookTitleMarkup
set -o errexit -o nounset -o pipefail
f=ftp/CouperinF/ArtDeToucherLeClavecin/ArtDeToucherLeClavecin-lys/titling.ily
grep -q -P -- '^\s*\\combine \\null \\vspace #3$' <(sed -n '18p' "$f")
sed -i '18d' "$f"
diff -u -- "$SESSION/$f" "$f" || true
test "$(diff -- "$SESSION/$f" "$f" | grep -c '^[<>]')" = 1
