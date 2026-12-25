# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: ana.py PIECEDIR OUTDIR
#
# heads.tsv: every note head with its point-and-click source, page,
#   system, staff and centre.
# digits.tsv: every TupletNumber-like digit glyph (text class) that touches
#   or lies within 0.02 pt of a staff line, with the line's index in its
#   staff (0 top, 4 bottom), whether the glyph centre lies outside the staff,
#   area and distance, and the source of the digit.
import sys, os, io, zipfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf, shapely
import geom
from measure import members, page_links, obj_src


def main():
    piecedir, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    H = open(os.path.join(out, "heads.tsv"), "w")
    D = open(os.path.join(out, "digits.tsv"), "w")
    print("key\tpage\tsystem\tstaff\tname\tx\ty\tsrc", file=H)
    print("key\tpage\tsystem\tname\tline\toutside\tarea\tdist\tx0\ty0\tx1\ty1\tsrc\thead", file=D)
    for key, data in members(piecedir):
        if not key.endswith(".pdf"):
            continue
        doc = pymupdf.open(stream=data, filetype="pdf")
        fonts = geom.FontCache(doc)
        for page in doc:
            pno = page.number + 1
            objs, staves, ss, erasers, unerased = geom.page_objects(doc, page, fonts.page_fonts(page.number))
            links = page_links(page)
            systs = geom.systems(staves, objs)
            where = {}
            for si, sy in enumerate(systs):
                for ti, st in enumerate(sy):
                    where[id(st)] = (si, ti)

            def locate(cx, cy):
                best, bd = None, 1e9
                for st in staves:
                    if st["x0"] - 5 <= cx <= st["x1"] + 5:
                        d = 0 if st["top"] <= cy <= st["bottom"] else min(abs(cy - st["top"]), abs(cy - st["bottom"]))
                        if d < bd:
                            best, bd = st, d
                return best
            heads = [o for o in objs if o["cls"] == "head"]
            htree = shapely.STRtree([h["geom"] for h in heads]) if heads else None
            for h in heads:
                x0, y0, x1, y1 = h["geom"].bounds
                cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
                st = locate(cx, cy)
                si, ti = where.get(id(st), (-1, -1)) if st else (-1, -1)
                print(key, pno, si, ti, h["name"], f"{cx:.3f}", f"{cy:.3f}", obj_src(h, links), sep="\t", file=H)
            for o in objs:
                if o["cls"] != "text" or o["name"] not in ("two", "three", "four", "five", "six", "seven", "eight", "nine", "one", "zero"):
                    continue
                g = o["geom"]
                x0, y0, x1, y1 = g.bounds
                cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
                st = locate(cx, cy)
                if st is None:
                    continue
                si = where.get(id(st), (-1, -1))[0]
                for li, ly in enumerate(st["lines"]):
                    line = shapely.box(st["x0"], ly - 0.1, st["x1"], ly + 0.1)
                    # exact line geometry from the page objects
                    cand = [s for s in objs if s["cls"] == "staff" and abs((s["geom"].bounds[1] + s["geom"].bounds[3]) / 2 - ly) < 0.3
                            and s["geom"].bounds[0] <= cx <= s["geom"].bounds[2]]
                    for s in cand:
                        inter = g.intersection(s["geom"])
                        area = 0.0 if inter.is_empty else inter.area
                        dist = 0.0 if area > 0 else g.distance(s["geom"])
                        if area > 0 or dist < 0.02:
                            outside = int(cy < st["top"] or cy > st["bottom"])
                            hd = ""
                            if htree is not None:
                                hd = obj_src(heads[int(htree.nearest(shapely.Point(cx, cy)))], links)
                            print(key, pno, si, o["name"], li, outside, f"{area:.6f}", f"{dist:.6f}",
                                  f"{x0:.3f}", f"{y0:.3f}", f"{x1:.3f}", f"{y1:.3f}", obj_src(o, links), hd, sep="\t", file=D)
        doc.close()
    H.close()
    D.close()


if __name__ == "__main__":
    main()
