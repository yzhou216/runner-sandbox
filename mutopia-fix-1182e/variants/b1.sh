#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# b1: BWV1041 with the bar check before \partial 8 at line 3 of
# mov3/mov3-violin-solo.ily again
set -o errexit -o nounset -o pipefail
. "$SESSION/variants/lib.sh"
f=ftp/BachJS/BWV1041/bach-bwv1041-part-violin-solo/bach-bwv1041-part-violin-solo-lys/mov3/mov3-violin-solo.ily
edit "$f" 3 's/^  \\partial 8 /  | \\partial 8 /'
check "$f" 2
