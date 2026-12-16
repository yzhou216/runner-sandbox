#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Sym9: s2, and no override of SpacingSpanner.spacing-increment in commonConductor
set -o errexit -o nounset -o pipefail
bash "$(dirname -- "$0")/s2.sh"
perl -0pi -e 's/\n[ \t]*(?:\\tag #.\w+ )?(?:\\once\s*)?\\override\s+Score\.SpacingSpanner\.spacing-increment\s*=\s*(?:#.\([^)]*\)|\S+)//' ftp/DvorakA/O95/Sym9/Sym9-lys/header.ily
grep -n 'SpacingSpanner\.spacing-increment' ftp/DvorakA/O95/Sym9/Sym9-lys/header.ily || true
