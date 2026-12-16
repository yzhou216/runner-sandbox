#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Sym9: s1, and no \break, \pageBreak, or \noBreak outside partPageBreak and scoreBreak
set -o errexit -o nounset -o pipefail
bash "$(dirname -- "$0")/s1.sh"
perl -pi -e 'next if /^(partPageBreak|scoreBreak) = /; s/\\tag\s*#.\w+\s*\\(?:no)?(?:page)?(?:[Bb]reak|PageBreak)\b//g; s/\\(?:noBreak|break|pageBreak|noPageBreak)\b//g' ftp/DvorakA/O95/Sym9/Sym9-lys/*.ly ftp/DvorakA/O95/Sym9/Sym9-lys/*.ily
grep -n '^partPageBreak\|^scoreBreak' ftp/DvorakA/O95/Sym9/Sym9-lys/header.ily
