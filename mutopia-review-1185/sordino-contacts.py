# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Contacts of the markup "con sordino" in the k581 scores and their
# variants.  Usage: sordino-contacts.py SCORES COLLIDE, where SCORES holds
# VARIANT/PAPER/k581-score.pdf and COLLIDE the VARIANT-PAPER.tsv that
# collide.py wrote for each.  For each score, prints the page and the box
# of each "con sordino", the distance of its lowest point above the top
# staff line of the staff below, and the contacts of collide.py whose box
# lies within the box of the words.
import csv
import pathlib
import sys

import pymupdf

scores, collide = map(pathlib.Path, sys.argv[1:3])
for pdf in sorted(scores.glob("*/*/k581-score.pdf")):
    variant, paper = pdf.parent.parent.name, pdf.parent.name
    rows = list(csv.reader(open(collide / f"{variant}-{paper}.tsv"), delimiter="\t"))
    doc = pymupdf.open(pdf)
    for page in doc:
        hits = page.search_for("con sordino")
        if not hits:
            continue
        # Staff lines: horizontal lines of the page, as y coordinates
        ys = sorted({round(p[1].y, 1) for d in page.get_drawings() for p in d["items"]
                     if p[0] == "l" and abs(p[1].y - p[2].y) < 0.01 and abs(p[2].x - p[1].x) > 50})
        for r in hits:
            below = [y for y in ys if y > r.y0]
            gap = (below[0] - r.y1) if below else float("nan")
            found = []
            for row in rows:
                if row[1] != f"p{page.number + 1}":
                    continue
                x0, y0, x1, y1 = map(float, row[4].split(","))
                if x0 >= r.x0 - 1 and x1 <= r.x1 + 1 and y0 >= r.y0 - 1 and y1 <= r.y1 + 1:
                    found.append(f"{row[2]}:{row[5]}")
            print(f"{variant} {paper} p{page.number + 1} con sordino at "
                  f"({r.x0:.1f}, {r.y0:.1f})-({r.x1:.1f}, {r.y1:.1f}): "
                  f"{gap:.1f} pt above the next staff line, {len(found)} contacts"
                  + (": " + ", ".join(found) if found else ""))
