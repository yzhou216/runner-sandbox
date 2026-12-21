#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# eq: minuit_chretiens with the two Stem length overrides at lines 207 and
# 209 written with a quote, #'length, in place of a backquote, #`length,
# which convert-ly does not convert
set -o errexit -o nounset -o pipefail
f=ftp/AdamA/minuit_chretiens/minuit_chretiens.ly
perl -i -pe "s/\\\\once \\\\override Stem #\`length = #22 /\\\\once \\\\override Stem #'length = #22 / if \$. == 207 || \$. == 209" "$f"
diff -u -- "$SESSION/$f" "$f" || true
test "$(diff -- "$SESSION/$f" "$f" | grep -c '^[<>]')" = 4
