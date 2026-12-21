#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# ef1: minuit_chretiens with the f of bar 16 at line 260 written as ^\f in place of the override and the markup
set -o errexit -o nounset -o pipefail
f=ftp/AdamA/minuit_chretiens/minuit_chretiens.ly
perl -i -pe "s/\\\\once \\\\override TextScript #'extra-offset = #'\\(0\\.0 \\. \\+4\\.0\\) la16\\^\\\\markup\\{\\\\dynamic f\\}/la16^\\\\f/ if \$. == 260" "$f"
diff -u -- "$SESSION/$f" "$f" || true
test "$(diff -- "$SESSION/$f" "$f" | grep -c '^[<>]')" = 2
