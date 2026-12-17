#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Sym9: no system-count of the Timpani in movement II (percussion.ly); the other seven stay
set -o errexit -o nounset -o pipefail
perl -0pi -e 's/\n[ \t]*\\layout \{ system-count = 5 \}//' ftp/DvorakA/O95/Sym9/Sym9-lys/percussion.ly
grep -n 'system-count' ftp/DvorakA/O95/Sym9/Sym9-lys/percussion.ly
test "$(grep -c 'system-count' ftp/DvorakA/O95/Sym9/Sym9-lys/percussion.ly)" = 1
