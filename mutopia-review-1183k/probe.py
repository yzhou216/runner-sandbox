# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: probe.py PDF PAGE XMIN OUT.txt
#
# Lists the objects on page PAGE (counted from 1) of PDF whose ink reaches
# right of XMIN pt: class, glyph name, bounds, and the point-and-click
# links whose rectangles meet the object.
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import geomx as geom


def main():
    pdf, pno, xmin, out = sys.argv[1], int(sys.argv[2]), float(sys.argv[3]), sys.argv[4]
    doc = pymupdf.open(pdf)
    fonts = geom.FontCache(doc)
    page = doc[pno - 1]
    links = [((ln["from"].x0, ln["from"].y0, ln["from"].x1, ln["from"].y1), ln.get("uri") or "") for ln in page.get_links()]
    objs = geom.page_objects(doc, page, fonts.page_fonts(page.number))[0]
    with open(out, "w") as w:
        print(f"file {pdf} page {pno} xmin {xmin}", file=w)
        for o in objs:
            x0, y0, x1, y1 = o["geom"].bounds
            if x1 <= xmin:
                continue
            near = [u.split("/")[-1] for r, u in links if r[0] <= x1 and r[2] >= x0 and r[1] <= y1 and r[3] >= y0]
            print(f"{o['cls']}\t{o['name']}\t{x0:.2f}\t{y0:.2f}\t{x1:.2f}\t{y1:.2f}\t{' '.join(near)}", file=w)
        # Objects of the same height band left of XMIN, for the context
        print("\nlinks with rectangles right of XMIN - 40", file=w)
        for r, u in links:
            if r[2] > xmin - 40:
                print(f"{r[0]:.2f}\t{r[1]:.2f}\t{r[2]:.2f}\t{r[3]:.2f}\t{u.split('/')[-1]}", file=w)


if __name__ == "__main__":
    main()
