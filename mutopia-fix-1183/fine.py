# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: fine.py PIECEDIR FINE.tsv STATE
#
# Measures again, with curves flattened far more finely than measure.py
# does (glyph curves in 4000 chords, path curves in chords under 0.0005 pt),
# the objects of one region of a page: for each line of FINE.tsv for STATE
# (state, file key, page, x0,y0,x1,y1), the shared area and the distance
# of every pair of objects inside the region, and the bounds of each.
import sys
import os
import math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import geom
import measure

geom.NSEG = 4000


def flatten_cubic(p, a, b, q):
    length = math.hypot(a.x - p.x, a.y - p.y) + math.hypot(b.x - a.x, b.y - a.y) + math.hypot(q.x - b.x, q.y - b.y)
    n = max(geom.NSEG, math.ceil(length / 0.0005))
    return [(((1 - t) ** 3) * p.x + 3 * ((1 - t) ** 2) * t * a.x + 3 * (1 - t) * t * t * b.x + t ** 3 * q.x,
             ((1 - t) ** 3) * p.y + 3 * ((1 - t) ** 2) * t * a.y + 3 * (1 - t) * t * t * b.y + t ** 3 * q.y)
            for t in (i / n for i in range(1, n + 1))]


geom.flatten_cubic = flatten_cubic


def main():
    piecedir, fine, state = sys.argv[1:4]
    want = [ln.rstrip("\n").split("\t") for ln in open(fine) if ln.startswith(state + "\t")]
    data = dict(measure.members(piecedir))
    print("key\tpage\tclsA\tnameA\tclsB\tnameB\tarea\tdist")
    for _, key, pno, region in want:
        x0, y0, x1, y1 = map(float, region.split(","))
        doc = pymupdf.open(stream=data[key], filetype="pdf")
        page = doc[int(pno) - 1]
        objs, staves, ss, erasers = geom.page_objects(doc, page, geom.FontCache(doc).page_fonts(page.number))
        box = geom.box(x0, y0, x1, y1)
        sel = [o for o in objs if o["geom"].intersects(box) and o["cls"] != "staff"]
        if len(sel) <= 12:
            for o in sel:
                print(key, pno, "bounds", o["cls"], o["name"], ",".join(f"{v:.4f}" for v in o["geom"].bounds), sep="\t")
        for i, a in enumerate(sel):
            for b in sel[i + 1:]:
                # In a large region, only accidentals or ledger lines with
                # slurs and ties, and note heads with note heads
                if len(sel) > 12 and {a["cls"], b["cls"]} not in ({"acc", "curve"}, {"curve", "ledger"}, {"head"}):
                    continue
                if a["geom"].distance(b["geom"]) > 0.05:
                    continue
                inter = a["geom"].intersection(b["geom"])
                print(key, pno, a["cls"], a["name"], b["cls"], b["name"],
                      f"{inter.area:.3e}", f"{a['geom'].distance(b['geom']):.5f}", sep="\t")


main()
