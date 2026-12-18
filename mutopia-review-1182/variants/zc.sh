#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# zc: ArtDeToucherLeClavecin without the InstrumentName.space-alist override of common.ily
set -o errexit -o nounset -o pipefail
f=ftp/CouperinF/ArtDeToucherLeClavecin/ArtDeToucherLeClavecin-lys/common.ily
grep -q -P -- '^\s*\\override InstrumentName\.space-alist = ' <(sed -n '81p' "$f")
sed -i '81d' "$f"
diff -u -- "$SESSION/$f" "$f" || true
test "$(diff -- "$SESSION/$f" "$f" | grep -c '^[<>]')" = 1
