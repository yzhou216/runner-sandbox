# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compressed pages of LilyPond PDFs, by the definition of 2026-12-25 15:00Z.

Usage: gaps3.py PDF...

A page is compressed if, on it, two consecutive staves of one system have
facing outer staff lines less than 5 staff spaces apart (middle lines less
than 9 apart), or two consecutive systems have facing outer staff lines
less than 8 staff spaces apart (middle lines less than 12 apart), the
default basic distances of LilyPond.  Gaps within 0.02 staff spaces of the
limit do not count.  Each staff is found by its own five lines, so scaled
staves keep their own extent; gaps are measured in the staff space of the
normal staves of the file (the most common one).  Staves joined by a
vertical line at their left end (the system start bar or bracket) belong to
one system.  Prints per PDF the compressed pages with the smallest gap of
each kind.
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



TOL = 0.02
for path in sys.argv[1:]:
    doc = pymupdf.open(path)
    pages = [staves(page) for page in doc]
    sizes = collections.Counter(round(s[2], 2) for st, _ in pages for s in st)
    ss = sizes.most_common(1)[0][0] if sizes else 1.0
    out = []
    for n, (st, vert) in enumerate(pages, 1):
        w, b = [], []
        for i, a in enumerate(st):
            below = [s for s in st[i + 1:] if s[3] < a[4] and s[4] > a[3]]
            if not below:
                continue
            nxt = below[0]
            gap = (nxt[0] - a[1]) / ss
            (w if joined(a, nxt, vert) else b).append(gap)
        cw = [g for g in w if g < 5 - TOL]
        cb = [g for g in b if g < 8 - TOL]
        if cw or cb:
            parts = []
            if cw:
                parts.append(f"within {min(cw):.2f}")
            if cb:
                parts.append(f"between {min(cb):.2f}")
            out.append(f"{n} ({', '.join(parts)})")
    print(f"{path}: {doc.page_count} pages, ss {ss:.3f} pt, {len(out)} compressed: {', '.join(out) or 'none'}")
