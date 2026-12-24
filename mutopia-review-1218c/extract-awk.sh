#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: extract-awk.sh ENGRAVE-PIECE.SH
#
# Prints the awk program of the mutopiacomposer check of engrave-piece.sh,
# the text between the quotes of the awk that xargs runs.
set -o errexit -o nounset -o pipefail
sed -n "/xargs --no-run-if-empty --delimiter='\\\\n' awk '\$/,/^' | LC_ALL=C sort --unique)\$/p" "$1" | sed '1d;$d'
