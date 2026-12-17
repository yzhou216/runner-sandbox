#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Sym9: no system-count in percussion.ly, the six of brass.ly stay, and f4
set -o errexit -o nounset -o pipefail
perl -0pi -e 's/\n[ \t]*\\layout \{ system-count = [45] \}//g' ftp/DvorakA/O95/Sym9/Sym9-lys/percussion.ly
if grep -n 'system-count' ftp/DvorakA/O95/Sym9/Sym9-lys/percussion.ly; then exit 1; fi
grep -c 'system-count' ftp/DvorakA/O95/Sym9/Sym9-lys/brass.ly
bash "$(dirname -- "$0")/f4.sh"
