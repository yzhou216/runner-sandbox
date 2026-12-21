#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# ch1: Chop-28-17 with the slur of the lower voice of the right hand in
# bars 30 to 34 at line 264 written without the direction ^
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
f=ftp/ChopinFF/O28/Chop-28-17/Chop-28-17-lys/Chop-28-17.ly
edit "$f" 264 's/\| r8 <e c\x27> \^\( <ds c\x27>/| r8 <e c\x27> ( <ds c\x27>/'
check "$f" 2
