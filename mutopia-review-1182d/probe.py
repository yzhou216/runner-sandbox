# Usage: probe.py PIECEDIR QUERIES
#
# Answers the queries of the file QUERIES about the PDFs of PIECEDIR, one
# per line:
#   out KEY PAGE        the objects of the page whose ink lies outside it
#   pt KEY PAGE X Y     the pairs of objects within 0.5 points of each
#                       other whose contact lies within 2 points of (X, Y),
#                       with the area and distance at full precision
# KEY is the key of measure.py, such as Sym9-a4-pdfs.zip/strings-Viola.pdf.
import sys
import io
import os
import zipfile

import pymupdf
import shapely

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geom  # noqa: E402


def members(piecedir):
    for f in sorted(os.listdir(piecedir)):
        p = os.path.join(piecedir, f)
        if not os.path.isfile(p):
            continue
        data = open(p, "rb").read()
        yield f, data
        if f.endswith(".zip"):
            with zipfile.ZipFile(io.BytesIO(data)) as z:
                for m in sorted(z.namelist()):
                    yield f"{f}/{m}", z.read(m)


def links_of(page):
    out = []
    for ln in page.get_links():
        uri = ln.get("uri") or ""
        if uri.startswith("textedit://"):
            r = ln["from"]
            out.append(((r.x0 + r.x1) / 2, (r.y0 + r.y1) / 2, uri.rsplit("/", 1)[-1]))
    return out


def nearest(links, x, y):
    if not links:
        return ""
    lx, ly, s = min(links, key=lambda t: (t[0] - x) ** 2 + (t[1] - y) ** 2)
    return f"{s} ({((lx - x) ** 2 + (ly - y) ** 2) ** 0.5:.1f})"


def main():
    piecedir, qfile = sys.argv[1], sys.argv[2]
    queries = [ln.split() for ln in open(qfile) if ln.strip() and not ln.startswith("#")]
    want = {q[1] for q in queries}
    docs = {k: d for k, d in members(piecedir) if k in want}
    for q in queries:
        kind, key, pno = q[0], q[1], int(q[2])
        print("==", " ".join(q))
        if key not in docs:
            print("   missing")
            continue
        doc = pymupdf.open(stream=docs[key], filetype="pdf")
        page = doc[pno - 1]
        fonts = geom.FontCache(doc)
        objs, staves, ss, erasers, unerased = geom.page_objects(doc, page, fonts.page_fonts(page.number))
        links = links_of(page)
        W, H = page.rect.width, page.rect.height
        if kind == "out":
            for o in objs:
                b = o["geom"].bounds
                if b[0] < 0 or b[1] < 0 or b[2] > W or b[3] > H:
                    print(f"   {o['cls']} {o.get('name', '')} bounds {b[0]:.2f},{b[1]:.2f},{b[2]:.2f},{b[3]:.2f}"
                          f" page {W:.2f}x{H:.2f} near {nearest(links, (b[0] + b[2]) / 2, (b[1] + b[3]) / 2)}")
            for s, g in erasers:
                b = g.bounds
                if b[2] > W or b[0] < 0:
                    print(f"   white bounds {b[0]:.2f},{b[1]:.2f},{b[2]:.2f},{b[3]:.2f}")
        elif kind == "pt":
            x, y = float(q[3]), float(q[4])
            geoms = [o["geom"] for o in objs]
            tree = shapely.STRtree(geoms)
            left, right = tree.query(geoms, predicate="dwithin", distance=0.5)
            for i, j in zip(left.tolist(), right.tolist()):
                if i >= j:
                    continue
                ga, gb = geoms[i], geoms[j]
                inter = ga.intersection(gb)
                area = inter.area if not inter.is_empty else 0.0
                if area > 0:
                    reg = inter.bounds
                else:
                    reg = shapely.shortest_line(ga, gb).bounds
                cx, cy = (reg[0] + reg[2]) / 2, (reg[1] + reg[3]) / 2
                if abs(cx - x) > 2 or abs(cy - y) > 2:
                    continue
                a, b = objs[i], objs[j]
                print(f"   {a['cls']} {a.get('name', '')} / {b['cls']} {b.get('name', '')}"
                      f" area {area:.6e} dist {ga.distance(gb):.6e} touches {ga.touches(gb)}"
                      f" intersects {ga.intersects(gb)} at {cx:.3f},{cy:.3f}"
                      f" near {nearest(links, cx, cy)}")


main()
