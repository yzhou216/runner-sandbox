#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# chS: Chop-28-17 without the nine uses of \sustainShift, which lifts a
# pedal mark by 3 staff spaces with extra-offset and lowers it again by 3
# with Y-offset
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
f=ftp/ChopinFF/O28/Chop-28-17/Chop-28-17-lys/Chop-28-17.ly
for n in 547 549 551 553 557 559 561 563 567; do
  edit "$f" "$n" 's/\| s4\. -\\sustainShift \\sd /| s4. \\sd /'
done
check "$f" 18
