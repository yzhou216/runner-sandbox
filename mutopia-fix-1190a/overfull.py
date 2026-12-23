# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Over-full pages of PDFs: ink of drawings or glyphs outside the page or
# closer to its edge than MARGIN points.  Usage: overfull.py PDF...
import sys
import pymupdf

MARGIN = 5.0
for path in sys.argv[1:]:
    doc = pymupdf.open(path)
    bad = []
    for page in doc:
        W, H = page.rect.width, page.rect.height
        rects = [d["rect"] for d in page.get_drawings()]
        for span in page.get_texttrace():
            for ch in span["chars"]:
                rects.append(pymupdf.Rect(ch[3]))
        rects = [r for r in rects if r.is_valid]
        if not rects:
            continue
        x0 = min(r.x0 for r in rects); y0 = min(r.y0 for r in rects)
        x1 = max(r.x1 for r in rects); y1 = max(r.y1 for r in rects)
        if x0 < MARGIN or y0 < MARGIN or x1 > W - MARGIN or y1 > H - MARGIN:
            bad.append(f"{page.number + 1} (ink {x0:.1f},{y0:.1f},{x1:.1f},{y1:.1f} of {W:.0f}x{H:.0f})")
    print(f"{path}: {doc.page_count} pages, over-full: {', '.join(bad) or 'none'}")
