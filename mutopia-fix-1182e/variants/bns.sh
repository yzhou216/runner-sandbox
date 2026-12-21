#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# bns: BWV1041 without the \fingerNoStaffPad at mov1:205, mov2:47, and
# mov2:67 and 68, and their \undo at mov1:206 and \undo and
# \revFingerNoStaffPad at mov2:56
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
d=ftp/BachJS/BWV1041/bach-bwv1041-part-violin-solo/bach-bwv1041-part-violin-solo-lys
m1=$d/mov1/mov1-violin-solo.ily m2=$d/mov2/mov2-violin-solo.ily m3=$d/mov3/mov3-violin-solo.ily defs=$d/common/definitions.ily

edit "$m1" 205 's/r16 \\fingerNoStaffPad a,,-2/r16 a,,-2/'
edit "$m1" 206 's/ \\undo\\fingerNoStaffPad \|$/ |/'
edit "$m2" 47 's/\[ g \\fingerNoStaffPad bes-1\]/[ g bes-1]/'
edit "$m2" 56 's/\\mark \\default \\undo \\fingerNoStaffPad \\revFingerNoStaffPad$/\\mark \\default/'
edit "$m2" 67 's/ \\fingerNoStaffPad a---1_4/ a---1_4/'
edit "$m2" 68 's/\\stemDown \\fingerNoStaffPad b8/\\stemDown b8/'
check "$m1" 4
check "$m2" 8
