#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# bfp: BWV1041 with the markup scrFingerFourPar at mov1:207, a 4 and a
# pair of parentheses printed over each other, written as the fingering 4
# in parentheses, -\parenthesize-4, without the \scrNoPad before it, and
# without the definitions of both
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
d=ftp/BachJS/BWV1041/bach-bwv1041-part-violin-solo/bach-bwv1041-part-violin-solo-lys
m1=$d/mov1/mov1-violin-solo.ily m2=$d/mov2/mov2-violin-solo.ily m3=$d/mov3/mov3-violin-solo.ily defs=$d/common/definitions.ily

edit "$m1" 207 's/^  \\scrNoPad d16_\\open\^\\scrFingerFourPar /  d16_\\open-\\parenthesize-4 /'
delete "$defs" "scrFingerFourPar = \\markup  \\combine  \\finger \" 4\" \\tiny \"( )\""
delete "$defs" "scrNoPad = \\once \\override TextScript.padding = #'()"
check "$m1" 2
check "$defs" 2
