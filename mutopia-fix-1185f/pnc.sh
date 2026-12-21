#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Turns on point-and-click in build-aux/engrave-piece.sh.  The build keeps
# the converted copy of each piece in build/ly/PIECE, so that the links of
# the PDFs lead to the lines that LilyPond read.
set -o errexit -o nounset -o pipefail
python3 -I - build-aux/engrave-piece.sh <<'PY'
import sys
path = sys.argv[1]
text = open(path).read()
pairs = [
    ("--define-default=no-point-and-click", "--define-default=point-and-click"),
]
for old, new in pairs:
    assert text.count(old) == 1, old
    text = text.replace(old, new)
open(path, "w").write(text)
PY
git diff -- build-aux
