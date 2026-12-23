#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# bv: BWV1041 with \include "common/version.ily" in place of
# \version "2.18.2" in its two entry files again
set -o errexit -o nounset -o pipefail
. "$SESSION/variants/lib.sh"
d=ftp/BachJS/BWV1041/bach-bwv1041-part-violin-solo/bach-bwv1041-part-violin-solo-lys
edit "$d/bach-bwv1041-part-violin-solo.ly" 18 's/^\\version "2\.18\.2"$/\\include "common\/version.ily"/'
check "$d/bach-bwv1041-part-violin-solo.ly" 2
edit "$d/bach-bwv1041-midi.ly" 16 's/^\\version "2\.18\.2"$/\\include "common\/version.ily"/'
check "$d/bach-bwv1041-midi.ly" 2
