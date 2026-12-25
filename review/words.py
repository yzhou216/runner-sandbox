# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Print the boxes of words on pages of the PDFs of a build.

Usage: words.py TAG LIST PDFDIR

Each line of LIST is "TAG PAPER FILE PAGE WORD"; lines of other tags are
skipped.  Boxes are in points from the top left of the page.
"""

import os
import sys

import pymupdf

tag, lst, pdfdir = sys.argv[1:4]
for line in open(lst):
    f = line.split()
    if len(f) < 5 or f[0] != tag:
        continue
    _, paper, name, page, word = f[:5]
    doc = pymupdf.open(os.path.join(pdfdir, paper, name + ".pdf"))
    pg = doc[int(page) - 1]
    for w in pg.get_text("words"):
        if w[4] == word:
            print(f"{paper} {name} {page} {word}: x {w[0]:.2f}..{w[2]:.2f} y {w[1]:.2f}..{w[3]:.2f}"
                  f" of {pg.rect.width:.2f}x{pg.rect.height:.2f}")
