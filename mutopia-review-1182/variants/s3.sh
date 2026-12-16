#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Sym9: s2, and no spacing settings in the paper blocks
set -o errexit -o nounset -o pipefail
bash "$(dirname -- "$0")/s2.sh"
sed -i -E '/^[[:space:]]*(system-system-spacing\.basic-distance|score-markup-spacing\.basic-distance|ragged-last-bottom|page-limit-inter-system-space) = /d' ftp/DvorakA/O95/Sym9/Sym9-lys/*.ly
grep -n 'spacing\|ragged\|page-limit' ftp/DvorakA/O95/Sym9/Sym9-lys/*.ly || true
