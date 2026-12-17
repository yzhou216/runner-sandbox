#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# ArtDeToucherLeClavecin: \pageBreak where each \newChapter stood
set -o errexit -o nounset -o pipefail
perl -pi -e 's/^(\\include "(?:preface|plan-methode|agrements|evolutions|preludes)\.ily")$/\\pageBreak\n$1/' ftp/CouperinF/ArtDeToucherLeClavecin/ArtDeToucherLeClavecin-lys/ArtDetoucherLeClavecin.ly
cat ftp/CouperinF/ArtDeToucherLeClavecin/ArtDeToucherLeClavecin-lys/ArtDetoucherLeClavecin.ly
test "$(grep -c '^\\pageBreak$' ftp/CouperinF/ArtDeToucherLeClavecin/ArtDeToucherLeClavecin-lys/ArtDetoucherLeClavecin.ly)" = 5
