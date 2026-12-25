# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: owners.py KEY PDF OUT.tsv
#
# Appends to OUT.tsv one line per accidental of PDF: KEY, page, glyph name,
# bounds, the gap to its note head, and the point-and-click link of the
# note head it belongs to,
# taken as the note-head-sized link whose left edge lies just right of the
# accidental and which overlaps it vertically (the nearest such link).
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import geomx as geom


def main():
    key, pdf, out = sys.argv[1:4]
    doc = pymupdf.open(pdf)
    fonts = geom.FontCache(doc)
    new = not os.path.exists(out)
    with open(out, "a") as w:
        if new:
            print("key\tpage\tname\tx0\ty0\tx1\ty1\tgap\towner", file=w)
        for page in doc:
            links = [((ln["from"].x0, ln["from"].y0, ln["from"].x1, ln["from"].y1), ln.get("uri") or "") for ln in page.get_links()]
            heads = [(r, u) for r, u in links if r[2] - r[0] < 12 and r[3] - r[1] < 12]
            objs = geom.page_objects(doc, page, fonts.page_fonts(page.number))[0]
            for o in objs:
                if o["cls"] != "acc":
                    continue
                x0, y0, x1, y1 = o["geom"].bounds
                cands = sorted((r[0] - x1, u) for r, u in heads
                               if x1 - 1.0 <= r[0] <= x1 + 8.0 and r[1] < y1 and r[3] > y0)
                owner = cands[0][1] if cands else ""
                gap = f"{cands[0][0]:.2f}" if cands else ""
                if "/" in owner:
                    owner = owner.split("/")[-1]
                print(f"{key}\t{page.number + 1}\t{o['name']}\t{x0:.2f}\t{y0:.2f}\t{x1:.2f}\t{y1:.2f}\t{gap}\t{owner}", file=w)


if __name__ == "__main__":
    main()
