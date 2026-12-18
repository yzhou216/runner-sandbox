#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# k0: the snapshot as it is, the base of the other variants
set -o errexit -o nounset -o pipefail
git diff --exit-code -- ftp
