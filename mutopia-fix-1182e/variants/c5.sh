#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# c5: c0 with \voiceTwo before the fis4 at prelude8.ly:180, bar 12 of
# prelude 8, where the second voice of the upper staff is still in the
# \voiceOne of prelude8.ly:177
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
old CouperinF/ArtDeToucherLeClavecin
d=ftp/CouperinF/ArtDeToucherLeClavecin/ArtDeToucherLeClavecin-lys

edit "$d/prelude8.ly" 180 's/^(\s*)fis4 fis8 s4\. \|/$1\\voiceTwo fis4 fis8 s4. |/'
check "$d/prelude8.ly" 2
