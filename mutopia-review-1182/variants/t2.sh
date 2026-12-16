#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Sym9: s1, and empty partPageBreak and scoreBreak
set -o errexit -o nounset -o pipefail
bash "$(dirname -- "$0")/s1.sh"
perl -pi -e 's/^partPageBreak = .*/partPageBreak = {}/; s/^scoreBreak = .*/scoreBreak = {}/' ftp/DvorakA/O95/Sym9/Sym9-lys/header.ily
grep -n '^partPageBreak\|^scoreBreak' ftp/DvorakA/O95/Sym9/Sym9-lys/header.ily
