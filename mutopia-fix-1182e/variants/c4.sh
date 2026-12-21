#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# c4: c0 without the \stemUp at prelude4.ly:66, bar 10 of prelude 4
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
old CouperinF/ArtDeToucherLeClavecin
d=ftp/CouperinF/ArtDeToucherLeClavecin/ArtDeToucherLeClavecin-lys

edit "$d/prelude4.ly" 66 's/s4 \\stemUp c\x278\\rest/s4 c\x278\\rest/'
check "$d/prelude4.ly" 2
