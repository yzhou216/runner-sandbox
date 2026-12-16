#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Sym9: s1, and no system-count settings
set -o errexit -o nounset -o pipefail
bash "$(dirname -- "$0")/s1.sh"
perl -pi -e 's/\\layout \{ system-count = \d+ \}//g' ftp/DvorakA/O95/Sym9/Sym9-lys/*.ly
! grep -n 'system-count' ftp/DvorakA/O95/Sym9/Sym9-lys/*.ly
