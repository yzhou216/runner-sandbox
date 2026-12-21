#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# ec3: minuit_chretiens with the cresc. of bar 23 at line 200 written as a text
# crescendo on the do'8 of the upper staff, \setTextCresc do'8\<, without
# the override
set -o errexit -o nounset -o pipefail
f=ftp/AdamA/minuit_chretiens/minuit_chretiens.ly
perl -i -pe "s/\\\\once \\\\override TextScript #'extra-offset = #'\\(0\\.0 \\. \\+10\\.5\\) mi2\\^\\\\markup\\{\\\\italic \\{cresc\\.\\}\\}/mi2/; s/\\[ \\\\pd do'8 /[ \\\\pd \\\\setTextCresc do'8\\\\< / if \$. == 200" "$f"
diff -u -- "$SESSION/$f" "$f" || true
test "$(diff -- "$SESSION/$f" "$f" | grep -c '^[<>]')" = 2
