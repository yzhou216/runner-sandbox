#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Turns on point-and-click in build-aux/engrave-piece.sh, so that the
# links of the PDFs lead to the lines of the copy in build/ly that
# LilyPond read.
set -o errexit -o nounset -o pipefail
sed --in-place 's/--define-default=no-point-and-click/--define-default=point-and-click/' build-aux/engrave-piece.sh
[[ $(grep --count -- '--define-default=point-and-click' build-aux/engrave-piece.sh) == 1 ]]
git diff --stat -- build-aux
