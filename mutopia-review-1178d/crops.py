# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: crops.py PIECEDIR ROWS.tsv OUTPREFIX
#
# Renders a crop of each contact of ROWS.tsv (the columns of contacts.tsv,
# with a header) from the PDFs of PIECEDIR, with a red frame 1 pt outside
# the contact, and lays them out 4 by 5 on contact sheets
# OUTPREFIX-NN.png, numbered as in OUTPREFIX.tsv.
import sys
import os
import io
import csv
import zipfile
import pymupdf
from PIL import Image, ImageDraw

Z = 5
HW, HH = 30, 20
COLS, ROWS = 4, 5


def pdfs(piecedir):
    out = {}
    for f in sorted(os.listdir(piecedir)):
        p = os.path.join(piecedir, f)
        if f.endswith(".pdf"):
            out[f] = open(p, "rb").read()
        elif f.endswith(".zip"):
            with zipfile.ZipFile(p) as z:
                for m in z.namelist():
                    if m.endswith(".pdf"):
                        out[f"{f}/{m}"] = z.read(m)
    return out


def main():
    piecedir, rows_path, prefix = sys.argv[1:4]
    rows = list(csv.DictReader(open(rows_path), delimiter="\t"))
    if not rows:
        return
    data = pdfs(piecedir)
    docs = {}
    cw, ch = 2 * HW * Z, 2 * HH * Z + 16
    sheets = []
    index = open(prefix + ".tsv", "w")
    print("n\tsheet\t" + "\t".join(rows[0].keys()), file=index)
    for n, r in enumerate(rows):
        key = r["key"]
        if key not in docs:
            docs[key] = pymupdf.open(stream=data[key], filetype="pdf") if key in data else None
        doc = docs[key]
        cell = Image.new("RGB", (cw, ch), "white")
        dr = ImageDraw.Draw(cell)
        if doc is not None:
            page = doc[int(r["page"]) - 1]
            x0, y0, x1, y1 = (float(r[k]) for k in ("x0", "y0", "x1", "y1"))
            cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
            clip = pymupdf.Rect(cx - HW, cy - HH, cx + HW, cy + HH)
            pix = page.get_pixmap(matrix=pymupdf.Matrix(Z, Z), clip=clip, alpha=False)
            im = Image.frombytes("RGB", (pix.width, pix.height), pix.samples)
            cell.paste(im, (0, 16))
            fx0, fy0 = (x0 - 1 - clip.x0) * Z, (y0 - 1 - clip.y0) * Z + 16
            fx1, fy1 = (x1 + 1 - clip.x0) * Z, (y1 + 1 - clip.y0) * Z + 16
            dr.rectangle([fx0, fy0, fx1, fy1], outline=(255, 0, 0), width=1)
        label = f"{n} {key.split('/')[-1][:22]} p{r['page']} {r['clsA']}x{r['clsB']} {float(r['area']):.2f}"
        dr.text((2, 2), label, fill=(0, 0, 160))
        dr.rectangle([0, 0, cw - 1, ch - 1], outline=(128, 128, 128))
        si, ci = divmod(n, COLS * ROWS)
        if si == len(sheets):
            sheets.append(Image.new("RGB", (cw * COLS, ch * ROWS), "white"))
        sheets[si].paste(cell, ((ci % COLS) * cw, (ci // COLS) * ch))
        print(n, si, *r.values(), sep="\t", file=index)
    for si, im in enumerate(sheets):
        im.save(f"{prefix}-{si:02d}.png", optimize=True)


if __name__ == "__main__":
    main()
