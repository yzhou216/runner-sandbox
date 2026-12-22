#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# m7: minuit_chretiens without the Stem length override at line 207 alone,
# the snapshot with the override at line 209 quoted with a backquote,
# #`length, again
set -o errexit -o nounset -o pipefail
. "$SESSION/variants/lib.sh"
f=ftp/AdamA/minuit_chretiens/minuit_chretiens.ly
edit "$f" 209 "s/\\\\once \\\\override Stem #'length = #22 /\\\\once \\\\override Stem #\`length = #22 /"
check "$f" 2
