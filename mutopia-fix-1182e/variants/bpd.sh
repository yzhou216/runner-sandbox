#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# bpd: BWV1041 without the \posScriptD of the tuplet number at mov2:65
# and its definition
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
d=ftp/BachJS/BWV1041/bach-bwv1041-part-violin-solo/bach-bwv1041-part-violin-solo-lys
m1=$d/mov1/mov1-violin-solo.ily m2=$d/mov2/mov2-violin-solo.ily m3=$d/mov3/mov3-violin-solo.ily defs=$d/common/definitions.ily

edit "$m2" 65 's/\\posScriptD b c_1/b c_1/'
delete "$defs" "posScriptD = \\once \\override TupletNumber.extra-offset= #'(0 . -1.4)"
check "$m2" 2
check "$defs" 1
