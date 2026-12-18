#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# g1: Sym9 without the \scoreBreak at line 17 of percussion.notesF.ily, the first of the four of the fourth movement
set -o errexit -o nounset -o pipefail
f=ftp/DvorakA/O95/Sym9/Sym9-lys/percussion.notesF.ily
perl -i -pe 's/ \\scoreBreak\b// if $. == 17' "$f"
diff -u -- "$SESSION/$f" "$f" || true
test "$(diff -- "$SESSION/$f" "$f" | grep -c '^[<>]')" = 2
