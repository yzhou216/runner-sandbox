# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: flaghead.py PIECEDIR OUT.tsv
#
# Every contact (shared area or distance 0) of a flag with a note head and
# of a note head with a note head, which geom.py takes as natural, with
# the geometry needed to sort them: the boxes, the shared area, the
# vertical and horizontal offsets of two heads in staff spaces, and
# whether the flag and the head touch a common stem.
import io
import os
import sys
import zipfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import shapely
import pymupdf
import geom


def pdfs(piecedir):
    for f in sorted(os.listdir(piecedir)):
        p = os.path.join(piecedir, f)
        if f.endswith(".zip"):
            with zipfile.ZipFile(p) as z:
                for m in sorted(z.namelist()):
                    if m.endswith(".pdf"):
                        yield f"{f}/{m}", z.read(m)


def main():
    piecedir, out = sys.argv[1:3]
    fo = open(out, "w")
    print("key\tpage\tnameA\tnameB\tarea\tdx_ss\tdy_ss\tshared_stem\tboxA\tboxB", file=fo)
    for key, data in pdfs(piecedir):
        doc = pymupdf.open(stream=data, filetype="pdf")
        fonts = geom.FontCache(doc)
        for page in doc:
            objs, staves, ss, erasers, unerased = geom.page_objects(doc, page, fonts.page_fonts(page.number))
            sel = [o for o in objs if o["cls"] in ("flag", "head", "stem")]
            if not sel:
                continue
            g = [o["geom"] for o in sel]
            tree = shapely.STRtree(g)
            L, R = tree.query(g, predicate="dwithin", distance=0.01)
            stems = {}
            for i, j in zip(L.tolist(), R.tolist()):
                if sel[j]["cls"] == "stem":
                    stems.setdefault(i, set()).add(j)
            for i, j in zip(L.tolist(), R.tolist()):
                if i >= j:
                    continue
                a, b = sel[i], sel[j]
                kinds = {a["cls"], b["cls"]}
                if kinds not in ({"flag", "head"}, {"head"}):
                    continue
                inter = a["geom"].intersection(b["geom"])
                area = inter.area if not inter.is_empty else 0.0
                if area == 0 and a["geom"].distance(b["geom"]) > 0:
                    continue
                if a["cls"] == "head" and b["cls"] == "flag":
                    a, b = b, a
                ba, bb = a["geom"].bounds, b["geom"].bounds
                st = geom.staff_for((ba[0] + ba[2]) / 2, (ba[1] + ba[3]) / 2, staves, 10 * ss)
                s = st["ss"] if st else ss
                dx = ((bb[0] + bb[2]) - (ba[0] + ba[2])) / 2 / s
                dy = ((bb[1] + bb[3]) - (ba[1] + ba[3])) / 2 / s
                shared = int(bool(stems.get(i, set()) & stems.get(j, set())))
                print(key, page.number + 1, a["name"], b["name"], f"{area:.5f}", f"{dx:.3f}", f"{dy:.3f}", shared,
                      ",".join(f"{v:.2f}" for v in ba), ",".join(f"{v:.2f}" for v in bb), sep="\t", file=fo)
        doc.close()
    fo.close()


if __name__ == "__main__":
    main()
