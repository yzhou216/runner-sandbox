#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# c3: c0 without the \slurDown at prelude7.ly:70, bar 14 of prelude 7,
# which holds until the \slurUp at prelude7.ly:78
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
old CouperinF/ArtDeToucherLeClavecin
d=ftp/CouperinF/ArtDeToucherLeClavecin/ArtDeToucherLeClavecin-lys

edit "$d/prelude7.ly" 70 's/\\voiceOne \\slurDown f\x2716/\\voiceOne f\x2716/'
check "$d/prelude7.ly" 2
