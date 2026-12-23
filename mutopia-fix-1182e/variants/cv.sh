#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# cv: ArtDeToucherLeClavecin without the \version "2.26.0" and the empty
# line after it at the top of ArtDetoucherLeClavecin.ly, as the update
# converts the file when it declares no version
set -o errexit -o nounset -o pipefail
. "$SESSION/variants/lib.sh"
f=ftp/CouperinF/ArtDeToucherLeClavecin/ArtDeToucherLeClavecin-lys/ArtDetoucherLeClavecin.ly
test "$(sed -n '1p' "$f")" = '\version "2.26.0"'
test -z "$(sed -n '2p' "$f")"
perl -i -ne 'print unless $. <= 2' "$f"
check "$f" 2
