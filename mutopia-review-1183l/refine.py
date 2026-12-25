# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: refine.py BORDER.tsv PIECE PIECEDIR OUT.tsv NSEG[,NSEG...]
#
# Measures again the borderline contacts of BORDER.tsv (rows of PIECE:
# a contact of distance 0 with an area under 0.01 pt^2, or a near miss
# under 0.02 pt, at 24 segments per curve) with finer flattening of the
# curves of glyphs and paths: for each NSEG, the page's objects are
# built anew and the contact of the same two classes nearest to the
# borderline point (within 1.5 pt) gives the area and distance.
import io
import os
import sys
import csv
import zipfile
import collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import geom


def pdf_bytes(piecedir, key):
    if "/" in key:
        z, m = key.split("/", 1)
        with zipfile.ZipFile(os.path.join(piecedir, z)) as zf:
            return zf.read(m)
    return open(os.path.join(piecedir, key), "rb").read()


def main():
    border, piece, piecedir, out, nsegs = sys.argv[1:6]
    nsegs = [int(n) for n in nsegs.split(",")]
    rows = [r for r in csv.DictReader(open(border), delimiter="\t") if r["piece"] == piece]
    bypage = collections.defaultdict(list)
    for r in rows:
        bypage[(r["key"], int(r["page"]))].append(r)
    f = open(out, "w")
    print("key\tpage\tclsA\tclsB\tcx\tcy\tarea24\tdist24\t" + "\t".join(f"area{n}\tdist{n}" for n in nsegs), file=f)
    for (key, pno), rs in sorted(bypage.items()):
        data = pdf_bytes(piecedir, key)
        res = {id(r): [] for r in rs}
        for n in nsegs:
            geom.NSEG = n
            doc = pymupdf.open(stream=data, filetype="pdf")
            page = doc[pno - 1]
            fonts = geom.FontCache(doc)
            objs, staves, ss, erasers, unerased = geom.page_objects(doc, page, fonts.page_fonts(pno - 1))
            cs = list(geom.contacts(objs, 0.05, staves))
            for r in rs:
                want = sorted([r["clsA"], r["clsB"]])
                cx, cy = float(r["cx"]), float(r["cy"])
                best = None
                for c in cs:
                    if sorted([c["a"]["cls"], c["b"]["cls"]]) != want:
                        continue
                    x = (c["reg"][0] + c["reg"][2]) / 2
                    y = (c["reg"][1] + c["reg"][3]) / 2
                    d = abs(x - cx) + abs(y - cy)
                    if d < 1.5 and (best is None or d < best[0]):
                        best = (d, c["area"], c["dist"])
                res[id(r)].append(f"{best[1]:.6f}\t{best[2]:.6f}" if best else "none\tnone")
            doc.close()
            f.flush()
        for r in rs:
            print(key, pno, r["clsA"], r["clsB"], r["cx"], r["cy"], r["area"], r["dist"], *res[id(r)], sep="\t", file=f)
    f.close()


if __name__ == "__main__":
    main()
