#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Sym9: no \scoreBreak in movement IV (percussion.notesF.ily); the other movements keep theirs
set -o errexit -o nounset -o pipefail
perl -ni -e 'next if /^\s*\\scoreBreak\s*$/; s/ \\scoreBreak\b//; print' ftp/DvorakA/O95/Sym9/Sym9-lys/percussion.notesF.ily
if grep -n 'scoreBreak' ftp/DvorakA/O95/Sym9/Sym9-lys/percussion.notesF.ily; then exit 1; fi
grep -c 'scoreBreak' ftp/DvorakA/O95/Sym9/Sym9-lys/percussion.notesA.ily ftp/DvorakA/O95/Sym9/Sym9-lys/percussion.notesL.ily ftp/DvorakA/O95/Sym9/Sym9-lys/percussion.notesS.ily
