#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# chA: Chop-28-17 without the \shapeSlurA of the slur at line 251
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
f=ftp/ChopinFF/O28/Chop-28-17/Chop-28-17-lys/Chop-28-17.ly
edit "$f" 251 's/ -\\shapeSlurA / /'
check "$f" 2
