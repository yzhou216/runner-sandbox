#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# sv: Sym9 with page-breaking-system-system-spacing.basic-distance = #12
# in the paper blocks of brass.ly, percussion.ly, strings.ly, and woods.ly
# again, as the update wrote it by hand
set -o errexit -o nounset -o pipefail
. "$SESSION/variants/lib.sh"
d=ftp/DvorakA/O95/Sym9/Sym9-lys
for x in brass:69 percussion:53 strings:52 woods:72; do
  f=$d/${x%%:*}.ly
  edit "$f" "${x#*:}" 's/^(  score-markup-spacing\.basic-distance = #20)$/$1\n  page-breaking-system-system-spacing.basic-distance = #12/'
  check "$f" 1
done
