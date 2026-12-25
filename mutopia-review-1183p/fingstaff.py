# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: fingstaff.py PIECEDIR OUT.tsv
#
# Every glyph that geom.py takes as natural on a staff line only because it
# is a fingering inside the staff (class fing), with the staff lines it
# touches (0 top to 4 bottom) and whether its centre lies inside the staff.
import os
import sys
import zipfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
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
    with open(out, "w") as fo:
        print("key\tpage\tname\tbox\tinside\tlines", file=fo)
        for key, data in pdfs(piecedir):
            doc = pymupdf.open(stream=data, filetype="pdf")
            fonts = geom.FontCache(doc)
            for page in doc:
                objs, staves, ss, erasers, unerased = geom.page_objects(doc, page, fonts.page_fonts(page.number))
                lines = [o for o in objs if o["cls"] == "staff"]
                for f in (o for o in objs if o["cls"] == "fing"):
                    b = f["geom"].bounds
                    cx, cy = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2
                    st = geom.staff_for(cx, cy, staves, 10 * ss)
                    hit = []
                    for ln in lines:
                        if ln["geom"].distance(f["geom"]) <= 0 or ln["geom"].intersection(f["geom"]).area > 0:
                            lb = ln["geom"].bounds
                            ly = (lb[1] + lb[3]) / 2
                            hit.append(round((ly - st["top"]) / st["ss"]) if st else -1)
                    inside = int(bool(st) and st["top"] < cy < st["bottom"])
                    print(key, page.number + 1, f["name"], ",".join(f"{v:.2f}" for v in b), inside,
                          ",".join(map(str, sorted(hit))), sep="\t", file=fo)
            doc.close()


if __name__ == "__main__":
    main()
