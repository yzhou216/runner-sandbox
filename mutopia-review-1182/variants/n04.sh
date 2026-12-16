#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Sym9: s2, and no override of KeySignature.break-align-anchor-alignment in commonConductor
set -o errexit -o nounset -o pipefail
bash "$(dirname -- "$0")/s2.sh"
perl -0pi -e 's/\n[ \t]*(?:\\tag #.\w+ )?(?:\\once\s*)?\\override\s+Score\.KeySignature\.break-align-anchor-alignment\s*=\s*(?:#.\([^)]*\)|\S+)//' ftp/DvorakA/O95/Sym9/Sym9-lys/header.ily
! grep -n 'KeySignature\.break-align-anchor-alignment' ftp/DvorakA/O95/Sym9/Sym9-lys/header.ily
