#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Sym9: the snapshot as it is, with the eight system-count settings, \scoreBreak in every movement, and page-breaking-system-system-spacing
set -o errexit -o nounset -o pipefail
grep -c 'system-count' ftp/DvorakA/O95/Sym9/Sym9-lys/brass.ly ftp/DvorakA/O95/Sym9/Sym9-lys/percussion.ly
grep -c 'scoreBreak' ftp/DvorakA/O95/Sym9/Sym9-lys/percussion.notes?.ily
