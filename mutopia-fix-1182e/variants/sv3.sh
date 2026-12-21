#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# sv3: Sym9 without the three \repeat percent of the parts that count the
# bars of the cello at strings.notesA.ily:1112 and of the cello and the
# double bass at strings.notesF.ily:906 and 1071, whose counters collide
# with stems and tuplet numbers; the lines are the same at b74d0eba1, the
# parent of the update commit
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
d=ftp/DvorakA/O95/Sym9/Sym9-lys
edit "$d/strings.notesA.ily" 1112 's/^    \\tag#\x27part \{ \\repeat percent 8 s2 \}\n$//'
edit "$d/strings.notesF.ily" 1071 's/^    \\tag#\x27part \\repeat percent 8 s1\n$//'
edit "$d/strings.notesF.ily" 906 's/^    \\tag#\x27part \\repeat percent 8 s1\n$//'
check "$d/strings.notesA.ily" 1
check "$d/strings.notesF.ily" 2
