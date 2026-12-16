#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Sym9: n08, and no override of CombineTextScript.whiteout in commonConductor
set -o errexit -o nounset -o pipefail
bash "$(dirname -- "$0")/n08.sh"
perl -0pi -e 's/\n[ \t]*\\override\s+Score\.CombineTextScript\.whiteout\s*=\s*##t//' ftp/DvorakA/O95/Sym9/Sym9-lys/header.ily
! grep -n 'whiteout = ' ftp/DvorakA/O95/Sym9/Sym9-lys/header.ily
