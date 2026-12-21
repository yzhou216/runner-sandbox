#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# ept: ArtDeToucherLeClavecin with the page-top-space of 19aa88db1 put back in the paper block of common.ily
set -o errexit -o nounset -o pipefail
f=ftp/CouperinF/ArtDeToucherLeClavecin/ArtDeToucherLeClavecin-lys/common.ily
grep -q -x -F '\paper {' <(sed -n '64p' "$f")
sed -i '64a\  page-top-space = #(* 5 mm)' "$f"
diff -u -- "$SESSION/$f" "$f" || true
test "$(diff -- "$SESSION/$f" "$f" | grep -c '^[<>]')" = 1
