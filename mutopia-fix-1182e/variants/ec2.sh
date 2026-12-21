#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# ec2: minuit_chretiens with the cresc. of bar 23 at line 200 written as a text
# crescendo on mi2, \setTextCresc mi2\<, which convert-ly writes as
# \crescTextCresc mi2\<, the \cresc of LilyPond 2.26, without the override
set -o errexit -o nounset -o pipefail
f=ftp/AdamA/minuit_chretiens/minuit_chretiens.ly
perl -i -pe "s/\\\\once \\\\override TextScript #'extra-offset = #'\\(0\\.0 \\. \\+10\\.5\\) mi2\\^\\\\markup\\{\\\\italic \\{cresc\\.\\}\\}/\\\\setTextCresc mi2\\\\</ if \$. == 200" "$f"
diff -u -- "$SESSION/$f" "$f" || true
test "$(diff -- "$SESSION/$f" "$f" | grep -c '^[<>]')" = 2
