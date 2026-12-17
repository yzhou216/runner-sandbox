#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# BWV1041: no line-break-permission override; the page-break-permission override stays
set -o errexit -o nounset -o pipefail
sed -i '/NonMusicalPaperColumn\.line-break-permission = ##f/d' ftp/BachJS/BWV1041/bach-bwv1041-part-violin-solo/bach-bwv1041-part-violin-solo-lys/common/parts-staff-single-instr.ily
if grep -n 'line-break-permission' ftp/BachJS/BWV1041/bach-bwv1041-part-violin-solo/bach-bwv1041-part-violin-solo-lys/common/parts-staff-single-instr.ily; then exit 1; fi
grep -n 'page-break-permission' ftp/BachJS/BWV1041/bach-bwv1041-part-violin-solo/bach-bwv1041-part-violin-solo-lys/common/parts-staff-single-instr.ily
