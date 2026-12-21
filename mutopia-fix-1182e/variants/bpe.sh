#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# bpe: BWV1041 without the \posScriptE of the fingering 3 at mov3:95 and
# its definition, and without the \fingerLeft at mov3:88, which sets the
# orientation of the fingerings of the chords from mov3:88 to the
# \fingerDown at mov3:142
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
d=ftp/BachJS/BWV1041/bach-bwv1041-part-violin-solo/bach-bwv1041-part-violin-solo-lys
m1=$d/mov1/mov1-violin-solo.ily m2=$d/mov2/mov2-violin-solo.ily m3=$d/mov3/mov3-violin-solo.ily defs=$d/common/definitions.ily

edit "$m3" 88 's/ \\fingerLeft <g,-3>/ <g,-3>/'
edit "$m3" 95 's/\| \\posScriptE <g-3>/| <g-3>/'
delete "$defs" "posScriptE = \\once \\override Fingering.extra-offset = #'(2 . -3.5)"
check "$m3" 4
check "$defs" 1
