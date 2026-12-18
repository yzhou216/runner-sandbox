#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# zms: minuit_chretiens without the InstrumentName space-alist override at line 304
set -o errexit -o nounset -o pipefail
f=ftp/AdamA/minuit_chretiens/minuit_chretiens.ly
grep -q -P -- '^\s*\\override Score\.InstrumentName #.space-alist = ' <(sed -n '304p' "$f")
sed -i '304d' "$f"
diff -u -- "$SESSION/$f" "$f" || true
test "$(diff -- "$SESSION/$f" "$f" | grep -c '^[<>]')" = 1
