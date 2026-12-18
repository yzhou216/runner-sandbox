#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# ct6: ArtDeToucherLeClavecin without the \combine \null \vspace #6 at line 6 of titling.ily, above the composer, in bookTitleMarkup
set -o errexit -o nounset -o pipefail
f=ftp/CouperinF/ArtDeToucherLeClavecin/ArtDeToucherLeClavecin-lys/titling.ily
grep -q -P -- '^\s*\\combine \\null \\vspace #6$' <(sed -n '6p' "$f")
sed -i '6d' "$f"
diff -u -- "$SESSION/$f" "$f" || true
test "$(diff -- "$SESSION/$f" "$f" | grep -c '^[<>]')" = 1
