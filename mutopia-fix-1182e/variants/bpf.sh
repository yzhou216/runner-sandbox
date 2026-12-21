#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# bpf: BWV1041 without the \posScriptF of the fingering 3 at mov3:112 and
# its definition
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
d=ftp/BachJS/BWV1041/bach-bwv1041-part-violin-solo/bach-bwv1041-part-violin-solo-lys
m1=$d/mov1/mov1-violin-solo.ily m2=$d/mov2/mov2-violin-solo.ily m3=$d/mov3/mov3-violin-solo.ily defs=$d/common/definitions.ily

edit "$m3" 112 's/\| \\posScriptF e\(-3/| e(-3/'
delete "$defs" "posScriptF = \\once \\override Fingering.extra-offset = #'(-0.2 . -7)"
check "$m3" 2
check "$defs" 1
