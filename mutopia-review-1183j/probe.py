# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: probe.py PDFS LIST OUTDIR
#
# Each line of LIST is "right STATE PIECE KEY PAGE" or "crop STATE PIECE
# KEY PAGE X Y [HALF]", with the PDF at PDFS/STATE/dist/ftp/PIECE/KEY (a
# PDF name or ZIP/MEMBER).  "right" prints the objects of the page whose
# ink ends more than 0.3 pt right of the right end of the staves, with
# their class, glyph name, and bounds, and renders a crop around each;
# "crop" renders the square of half side HALF (default 12 pt) around X, Y
# at 8 times the size.  Crops go to OUTDIR.
import os
import sys
import zipfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import geom


def load(root, state, piece, key):
    base = os.path.join(root, state, "dist", "ftp", piece)
    if "/" in key:
        z, m = key.split("/", 1)
        with zipfile.ZipFile(os.path.join(base, z)) as f:
            return f.read(m)
    return open(os.path.join(base, key), "rb").read()


def crop(page, x, y, half, path, zoom=8):
    clip = pymupdf.Rect(x - half, y - half, x + half, y + half)
    page.get_pixmap(matrix=pymupdf.Matrix(zoom, zoom), clip=clip).save(path)


def main():
    root, listing, out = sys.argv[1:4]
    os.makedirs(out, exist_ok=True)
    for n, line in enumerate(open(listing)):
        p = line.split()
        if not p or p[0].startswith("#"):
            continue
        mode, state, piece, key, page = p[:5]
        doc = pymupdf.open(stream=load(root, state, piece, key), filetype="pdf")
        pg = doc[int(page) - 1]
        tag = f"{n:03d}-{state}-{key.replace('/', '_')}-p{page}"
        if mode == "crop":
            x, y = float(p[5]), float(p[6])
            half = float(p[7]) if len(p) > 7 else 12
            crop(pg, x, y, half, os.path.join(out, f"{tag}-{x:.0f}-{y:.0f}.png"))
            print(f"crop {tag} {x} {y}")
            continue
        fonts = geom.FontCache(doc)
        objs, staves, ss, _, _ = geom.page_objects(doc, pg, fonts.page_fonts(pg.number))
        end = max(s["x1"] for s in staves)
        for i, o in enumerate(objs):
            b = o["geom"].bounds
            if b[2] > end + 0.3:
                print(f"right {tag} staff_end {end:.2f} {o['cls']} {o['name']} " + " ".join(f"{v:.2f}" for v in b))
                crop(pg, b[2] - 6, (b[1] + b[3]) / 2, 14, os.path.join(out, f"{tag}-obj{i}.png"))
        doc.close()


if __name__ == "__main__":
    main()
