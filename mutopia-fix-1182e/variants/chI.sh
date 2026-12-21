#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# chI: Chop-28-17 without the \shapeSlurI of the slur at line 314
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
f=ftp/ChopinFF/O28/Chop-28-17/Chop-28-17-lys/Chop-28-17.ly
edit "$f" 314 's/ -\\shapeSlurI / /'
check "$f" 2
