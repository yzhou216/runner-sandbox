#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# c2: c0 with the rest g,8\rest of the second voice of the lower staff at
# prelude5.ly:98, the last bar of prelude 5, written as r8
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
old CouperinF/ArtDeToucherLeClavecin
d=ftp/CouperinF/ArtDeToucherLeClavecin/ArtDeToucherLeClavecin-lys

edit "$d/prelude5.ly" 98 's/g,8\\rest e,/r8 e,/'
check "$d/prelude5.ly" 2
