#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Sym9: p12f4, and no system-system-spacing.basic-distance = #18 in the paper blocks of the parts
set -o errexit -o nounset -o pipefail
bash "$(dirname -- "$0")/p12f4.sh"
sed -i '/^  system-system-spacing\.basic-distance = #18$/d' ftp/DvorakA/O95/Sym9/Sym9-lys/brass.ly ftp/DvorakA/O95/Sym9/Sym9-lys/percussion.ly ftp/DvorakA/O95/Sym9/Sym9-lys/strings.ly ftp/DvorakA/O95/Sym9/Sym9-lys/woods.ly
if grep -n '^  system-system-spacing' ftp/DvorakA/O95/Sym9/Sym9-lys/*.ly; then exit 1; fi
grep -n 'page-breaking' ftp/DvorakA/O95/Sym9/Sym9-lys/*.ly
