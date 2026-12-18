#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# zmf: minuit_chretiens without the Stem flag-style override at line 207
set -o errexit -o nounset -o pipefail
f=ftp/AdamA/minuit_chretiens/minuit_chretiens.ly
perl -i -pe 's/\\once \\override Stem #`flag-style = #`no-flag // if $. == 207' "$f"
diff -u -- "$SESSION/$f" "$f" || true
test "$(diff -- "$SESSION/$f" "$f" | grep -c '^[<>]')" = 2
