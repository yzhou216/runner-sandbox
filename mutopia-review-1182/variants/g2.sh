#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# g2: Sym9 without the \scoreBreak at line 27 of percussion.notesF.ily, the second of the four of the fourth movement
set -o errexit -o nounset -o pipefail
f=ftp/DvorakA/O95/Sym9/Sym9-lys/percussion.notesF.ily
grep -q -P -- '^\s*\\scoreBreak\s*$' <(sed -n '27p' "$f")
sed -i '27d' "$f"
diff -u -- "$SESSION/$f" "$f" || true
test "$(diff -- "$SESSION/$f" "$f" | grep -c '^[<>]')" = 1
