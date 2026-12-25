# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Compressed pages of LilyPond PDFs, measured in staff spaces.
#
# Usage: gaps.py PDF...
#
# For each page, finds the staves (five equally spaced horizontal lines
# longer than a third of the width of the page) and the gap between each
# staff and the next one below it that overlaps it horizontally.  A gap
# below 5 staff spaces, the gap that the default basic-distance of 9 staff
# spaces between the middle lines of two staves leaves, means that
# LilyPond compressed the page below its natural spacing.  Prints, per
# PDF, each such page with its smallest gap in staff spaces.
import collections
import sys

import pymupdf


def staves(page):
    lines = collections.defaultdict(list)
    for drawing in page.get_drawings():
        for item in drawing["items"]:
            if item[0] == "l":
                p, q = item[1], item[2]
                if abs(p.y - q.y) < 0.01 and abs(q.x - p.x) > page.rect.width / 3:
                    lines[(round(min(p.x, q.x)), round(max(p.x, q.x)))].append(round(p.y, 2))
            elif item[0] == "re":
                r = item[1]
                if r.height < 1.0 and r.width > page.rect.width / 3:
                    lines[(round(r.x0), round(r.x1))].append(round((r.y0 + r.y1) / 2, 2))
    result = []
    for (x0, x1), ys in lines.items():
        ys = sorted(set(ys))
        i = 0
        while i + 4 < len(ys):
            five = ys[i:i + 5]
            steps = [b - a for a, b in zip(five, five[1:])]
            if max(steps) - min(steps) < 0.3 and max(steps) < 10:
                result.append((five[0], five[4], (five[4] - five[0]) / 4, x0, x1))
                i += 5
            else:
                i += 1
    return sorted(result)


status = 0
for path in sys.argv[1:]:
    doc = pymupdf.open(path)
    pages = []
    for n, page in enumerate(doc, 1):
        st = staves(page)
        gaps = []
        for i, (top, bottom, ss, x0, x1) in enumerate(st):
            below = [s for s in st[i + 1:] if s[3] < x1 and s[4] > x0]
            if not below:
                continue
            nxt = below[0]
            if abs(nxt[2] - ss) > 0.05:
                continue
            gaps.append((nxt[0] - bottom) / ss)
        if gaps and min(gaps) < 5 - 0.01:
            pages.append(f"{n} ({min(gaps):.2f} ss, {sum(g < 4.99 for g in gaps)} of {len(gaps)} gaps)")
    print(f"{path}: {doc.page_count} pages, compressed: {', '.join(pages) or 'none'}")
