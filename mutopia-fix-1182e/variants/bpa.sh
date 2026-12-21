#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# bpa: BWV1041 without the \posScriptA of the f at mov1:87 and its
# definition
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
d=ftp/BachJS/BWV1041/bach-bwv1041-part-violin-solo/bach-bwv1041-part-violin-solo-lys
m1=$d/mov1/mov1-violin-solo.ily m2=$d/mov2/mov2-violin-solo.ily m3=$d/mov3/mov3-violin-solo.ily defs=$d/common/definitions.ily

edit "$m1" 87 's/^  \\posScriptA g\x2716/  g\x2716/'
delete "$defs" "posScriptA = \\once \\override DynamicText.extra-offset = #'(-1.7 . 1.1)"
check "$m1" 2
check "$defs" 1
