#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# bpg: BWV1041 without the three \posScriptG of the fingerings at
# mov3:189, 191, and 209 and its definition
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
d=ftp/BachJS/BWV1041/bach-bwv1041-part-violin-solo/bach-bwv1041-part-violin-solo-lys
m1=$d/mov1/mov1-violin-solo.ily m2=$d/mov2/mov2-violin-solo.ily m3=$d/mov3/mov3-violin-solo.ily defs=$d/common/definitions.ily

edit "$m3" 189 's/\\posScriptG b\x274/b\x274/'
edit "$m3" 191 's/\\posScriptG b\x274/b\x274/'
edit "$m3" 209 's/\\posScriptG a4_1/a4_1/'
delete "$defs" "posScriptG = \\once \\override Fingering.extra-offset = #'(0 . 2)"
check "$m3" 6
check "$defs" 1
