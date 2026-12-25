# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Measure the gaps between staves and systems on the pages of PDFs.

Usage: pdfgaps.py PDFDIR OUT

For each page of PDFDIR/{a4,let}/*.pdf, find the staves (five long
horizontal lines at equal distances) and group them into systems by the
vertical lines at their left end that join them, such as the start bar of
a system.  Write one JSON line per page with the smallest gap between two
staves of a system and between two systems, in staff spaces of the staves
themselves (the distance between their lines).
"""

import collections
import glob
import json
import os
import sys

import pymupdf

pdfdir, out = sys.argv[1:3]


def segments(page):
    """Horizontal and vertical segments of the drawings of PAGE."""
    hor, ver = [], []
    for d in page.get_drawings():
        for it in d["items"]:
            if it[0] == "l":
                p, q = it[1], it[2]
                if abs(p.y - q.y) < 0.01 and abs(p.x - q.x) > 0:
                    hor.append((min(p.x, q.x), max(p.x, q.x), p.y))
                elif abs(p.x - q.x) < 0.01:
                    ver.append((p.x, min(p.y, q.y), max(p.y, q.y)))
            elif it[0] == "re":
                r = it[1]
                if r.height < 0.6 and r.width > r.height * 20:
                    hor.append((r.x0, r.x1, (r.y0 + r.y1) / 2))
                elif r.width < 1.5 and r.height > r.width * 5:
                    ver.append(((r.x0 + r.x1) / 2, r.y0, r.y1))
            elif it[0] == "qu":
                q = it[1].rect
                if q.height < 0.6 and q.width > q.height * 20:
                    hor.append((q.x0, q.x1, (q.y0 + q.y1) / 2))
                elif q.width < 1.5 and q.height > q.width * 5:
                    ver.append(((q.x0 + q.x1) / 2, q.y0, q.y1))
    return hor, ver


def staves(hor, width):
    """Staves as (x0, x1, top, bottom, space), from long lines."""
    long = [h for h in hor if h[1] - h[0] > width * 0.15]
    rows = collections.defaultdict(list)
    for x0, x1, y in long:
        rows[(round(x0), round(x1))].append(y)
    found = []
    for (x0, x1), ys in rows.items():
        ys = sorted(set(round(y, 3) for y in ys))
        i = 0
        while i + 4 < len(ys):
            d = [ys[i + k + 1] - ys[i + k] for k in range(4)]
            if max(d) - min(d) < 0.02 and min(d) > 1:
                found.append((x0, x1, ys[i], ys[i + 4], sum(d) / 4))
                i += 5
            else:
                i += 1
    return sorted(found, key=lambda s: s[2])


def systems(sts, ver):
    """Group staves joined by a vertical line at their left end."""
    groups = [[s] for s in sts]
    for x, y0, y1 in ver:
        hit = [g for g in groups
               if any(abs(x - s[0]) < 3 and y0 - 0.5 <= s[2] and y1 + 0.5 >= s[3] for s in g)]
        if len(hit) > 1:
            merged = [s for g in hit for s in g]
            groups = [g for g in groups if g not in hit] + [merged]
    return sorted((sorted(g, key=lambda s: s[2]) for g in groups), key=lambda g: g[0][2])


with open(out, "w") as fh:
    for path in sorted(glob.glob(os.path.join(pdfdir, "*", "*.pdf"))):
        paper = os.path.basename(os.path.dirname(path))
        name = os.path.splitext(os.path.basename(path))[0]
        doc = pymupdf.open(path)
        for k, page in enumerate(doc, 1):
            hor, ver = segments(page)
            sts = staves(hor, page.rect.width)
            sys_ = systems(sts, ver)
            sg, yg = [], []
            for g in sys_:
                for a, b in zip(g, g[1:]):
                    sg.append(round((b[2] - a[3]) / ((a[4] + b[4]) / 2), 4))
            for a, b in zip(sys_, sys_[1:]):
                sp = (a[-1][4] + b[0][4]) / 2
                yg.append(round((b[0][2] - a[-1][3]) / sp, 4))
            fh.write(json.dumps({"paper": paper, "file": name, "page": k,
                                 "staves": len(sts), "systems": len(sys_),
                                 "per_system": [len(g) for g in sys_],
                                 "staff_gaps": sg, "system_gaps": yg}) + "\n")
