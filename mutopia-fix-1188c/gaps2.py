# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compressed pages of LilyPond PDFs, within systems and between them.

Usage: gaps2.py PDF...

Finds the staves of each page as gaps.py does, and the systems: staves
joined by a vertical line at their left end (the system start bar or
bracket) belong to one system.  Within a system, a gap under 5 staff
spaces between two staves (a distance of the middle lines under the
default basic-distance 9) means compression.  Between systems, a gap under
max(10 mm, 8 staff spaces) - 4 staff spaces, the basic and minimum
distance of system-system-spacing in these editions, means compression.
Prints per PDF the pages of each kind with the smallest gap.
"""
import collections
import sys

import pymupdf


def staves(page):
    lines = collections.defaultdict(list)
    vert = []
    for drawing in page.get_drawings():
        for item in drawing["items"]:
            if item[0] == "l":
                p, q = item[1], item[2]
                if abs(p.y - q.y) < 0.01 and abs(q.x - p.x) > page.rect.width / 3:
                    lines[(round(min(p.x, q.x)), round(max(p.x, q.x)))].append(round(p.y, 2))
                elif abs(p.x - q.x) < 0.01 and abs(q.y - p.y) > 5:
                    vert.append((p.x, min(p.y, q.y), max(p.y, q.y)))
            elif item[0] == "re":
                r = item[1]
                if r.height < 1.0 and r.width > page.rect.width / 3:
                    lines[(round(r.x0), round(r.x1))].append(round((r.y0 + r.y1) / 2, 2))
                elif r.width < 3.0 and r.height > 5:
                    vert.append(((r.x0 + r.x1) / 2, r.y0, r.y1))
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
    return sorted(result), vert


def joined(a, b, vert):
    # A vertical line near the left end of both staves that spans from one
    # to the other
    x = max(a[3], b[3])
    return any(abs(vx - x) < 12 and y0 <= a[1] + 0.5 and y1 >= b[0] - 0.5 for vx, y0, y1 in vert)


for path in sys.argv[1:]:
    doc = pymupdf.open(path)
    within, between = [], []
    for n, page in enumerate(doc, 1):
        st, vert = staves(page)
        w, b = [], []
        for i, a in enumerate(st):
            below = [s for s in st[i + 1:] if s[3] < a[4] and s[4] > a[3]]
            if not below:
                continue
            nxt = below[0]
            if abs(nxt[2] - a[2]) > 0.05:
                continue
            ss = a[2]
            gap = (nxt[0] - a[1]) / ss
            if joined(a, nxt, vert):
                if gap < 5 - 0.01:
                    w.append(gap)
            else:
                nat = max(28.3465 / ss, 8) - 4
                if gap < nat - 0.01:
                    b.append(gap)
        if w:
            within.append(f"{n} ({min(w):.2f} ss, {len(w)})")
        if b:
            between.append(f"{n} ({min(b):.2f} ss, {len(b)})")
    print(f"{path}: {doc.page_count} pages; within systems: {', '.join(within) or 'none'}; "
          f"between systems: {', '.join(between) or 'none'}")
