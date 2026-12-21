#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# emf: minuit_chretiens with the forced-distance override of 1e22e2140 put back after line 308
set -o errexit -o nounset -o pipefail
f=ftp/AdamA/minuit_chretiens/minuit_chretiens.ly
grep -q -F 'context Lyrics \with { associatedVoice = #"melodie" } \chant' <(sed -n '308p' "$f")
sed -i "308a\\    \\\\override VerticalAlignment #'forced-distance = #3" "$f"
diff -u -- "$SESSION/$f" "$f" || true
test "$(diff -- "$SESSION/$f" "$f" | grep -c '^[<>]')" = 1
