# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Ink past the right margin of LilyPond PDFs.

Usage: overrun.py PDF...

With OVERRUN_CROPS set to a directory, also writes for each such page a
crop around its largest excess as a PNG, at most OVERRUN_MAX (default 40)
per PDF.

The right margin of a page is the right end of its longest staff lines.
Prints per PDF each page with ink (a drawing or a glyph) whose right edge
lies more than 0.5 pt past it, with the largest excess and what the ink is.
"""
import collections
import os
import sys

import pymupdf


def margin(page):
    ends = collections.Counter()
    for drawing in page.get_drawings():
        for item in drawing["items"]:
            if item[0] == "l":
                p, q = item[1], item[2]
                if abs(p.y - q.y) < 0.01 and abs(q.x - p.x) > page.rect.width / 3:
                    ends[round(max(p.x, q.x), 1)] += 1
            elif item[0] == "re":
                r = item[1]
                if r.height < 1.0 and r.width > page.rect.width / 3:
                    ends[round(r.x1, 1)] += 1
    return max(ends) if ends else None


for path in sys.argv[1:]:
    doc = pymupdf.open(path)
    found = []
    for n, page in enumerate(doc, 1):
        m = margin(page)
        if m is None:
            continue
        over = []
        for drawing in page.get_drawings():
            r = drawing["rect"]
            if r.x1 > m + 0.5 and r.x0 < page.rect.width:
                kinds = "".join(sorted({i[0] for i in drawing["items"]}))
                over.append((r.x1 - m, f"drawing {kinds} w {drawing.get('width') or 0:.2f} {'fill' if drawing.get('fill') else 'stroke'} {r.x1 - r.x0:.1f}x{r.y1 - r.y0:.1f}", round(r.y0), r))
        raw = page.get_text("rawdict")
        for block in raw["blocks"]:
            for line in block.get("lines", []):
                for span in line["spans"]:
                    for ch in span["chars"]:
                        x1 = ch["bbox"][2]
                        if x1 > m + 0.5:
                            over.append((x1 - m, f"{span['font']} {ch['c']!r}", round(ch["bbox"][1]), pymupdf.Rect(ch["bbox"])))
        if over:
            worst = max(over, key=lambda o: o[0])
            found.append(f"{n} ({worst[0]:.1f} pt, {worst[1]}, y {worst[2]}, {len(over)} items)")
            crops = os.environ.get("OVERRUN_CROPS")
            if crops and len(found) <= int(os.environ.get("OVERRUN_MAX", "40")):
                r = worst[3]
                clip = pymupdf.Rect(m - 140, r.y0 - 45, page.rect.width, r.y1 + 45) & page.rect
                name = os.path.basename(path)[:-4] + f"-p{n}.png"
                page.get_pixmap(clip=clip, dpi=150).save(os.path.join(crops, name))
    print(f"{path}: {len(doc)} pages; past the right margin: {', '.join(found) if found else 'none'}")
