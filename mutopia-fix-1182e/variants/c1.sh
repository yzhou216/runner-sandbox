#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# c1: c0 with the rest d4\rest of the second voice of the lower staff at
# prelude5.ly:77, bar 4 of prelude 5, written as r4
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
old CouperinF/ArtDeToucherLeClavecin
d=ftp/CouperinF/ArtDeToucherLeClavecin/ArtDeToucherLeClavecin-lys

edit "$d/prelude5.ly" 77 's/s2 d4\\rest fis \|/s2 r4 fis |/'
check "$d/prelude5.ly" 2
