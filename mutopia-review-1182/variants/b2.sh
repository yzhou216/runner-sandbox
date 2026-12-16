#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# BWV1041: b1, and empty \mbreak and \mPageBreak
set -o errexit -o nounset -o pipefail
bash "$(dirname -- "$0")/b1.sh"
sed -i 's/^mbreak={\\break}/mbreak={}/; s/^mPageBreak={\\pageBreak}/mPageBreak={}/' ftp/BachJS/BWV1041/bach-bwv1041-part-violin-solo/bach-bwv1041-part-violin-solo-lys/common/definitions.ily
grep -n '^mbreak\|^mPageBreak' ftp/BachJS/BWV1041/bach-bwv1041-part-violin-solo/bach-bwv1041-part-violin-solo-lys/common/definitions.ily
