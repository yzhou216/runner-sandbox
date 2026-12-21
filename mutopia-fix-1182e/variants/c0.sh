#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# c0: ArtDeToucherLeClavecin at c72bf4f8f, the parent of its update
# commit, in the syntax of LilyPond 2.11, the base of the variants c1 to
# c5
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
old CouperinF/ArtDeToucherLeClavecin
d=ftp/CouperinF/ArtDeToucherLeClavecin/ArtDeToucherLeClavecin-lys

