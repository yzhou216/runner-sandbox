#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Sym9: p2 and f4
set -o errexit -o nounset -o pipefail
here=$(dirname -- "$0")
bash "$here/p2.sh"
bash "$here/f4.sh"
