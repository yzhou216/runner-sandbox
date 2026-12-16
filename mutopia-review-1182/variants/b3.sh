#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# BWV1041: b2, and no ragged or spacing settings in paper.ily
set -o errexit -o nounset -o pipefail
bash "$(dirname -- "$0")/b2.sh"
sed -i -E '/^[[:space:]]*(ragged-[a-z-]+|[a-z]+-[a-z]+-spacing) = /d' ftp/BachJS/BWV1041/bach-bwv1041-part-violin-solo/bach-bwv1041-part-violin-solo-lys/common/paper.ily
grep -c 'spacing\|ragged' ftp/BachJS/BWV1041/bach-bwv1041-part-violin-solo/bach-bwv1041-part-violin-solo-lys/common/paper.ily || true
