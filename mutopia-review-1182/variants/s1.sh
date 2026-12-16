#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Sym9: no page-break-permission override in the parts
set -o errexit -o nounset -o pipefail
perl -0pi -e 's/\n[ \t]*\\tag #.part \\override Score\.NonMusicalPaperColumn\.page-break-permission\s*=\s*##f//' ftp/DvorakA/O95/Sym9/Sym9-lys/header.ily
! grep -n 'page-break-permission' ftp/DvorakA/O95/Sym9/Sym9-lys/header.ily
