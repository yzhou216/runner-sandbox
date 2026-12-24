# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: inspect.py PDFS REQUESTS.tsv OUT
#
# PDFS holds one directory per state, each with the dist/ftp tree of the
# engrave job.  Each line of REQUESTS.tsv names a state, a PDF of the
# piece (FILE.zip/MEMBER for a PDF in a zip file), a page, a mode, and its
# arguments:
#
#   crop X0 Y0 X1 Y1 ZOOM   renders the rectangle to OUT/NAME.png
#   text                    writes the text of the page to OUT/NAME.txt
#   spans                   writes each text span with its font, size, and
#                           box to OUT/NAME.txt
#   outside ZOOM            lists the text spans and drawings whose box
#                           leaves the page and renders the strip of the
#                           page around each to OUT/NAME-N.png
import sys
import os
import zipfile
import pymupdf


def find(pdfs, state, rel):
    for root, _, names in os.walk(os.path.join(pdfs, state, "dist", "ftp")):
        for n in names:
            p = os.path.join(root, n)
            if "/" in rel:
                z, member = rel.split("/", 1)
                if n == z:
                    with zipfile.ZipFile(p) as f:
                        for m in f.namelist():
                            if m == member or m.endswith("/" + member):
                                return pymupdf.open(stream=f.read(m), filetype="pdf")
            elif n == rel:
                return pymupdf.open(p)
    raise SystemExit(f"not found: {state} {rel}")


def main():
    pdfs, req, out = sys.argv[1:4]
    os.makedirs(out, exist_ok=True)
    for line in open(req):
        if not line.strip() or line.startswith("#"):
            continue
        f = line.rstrip("\n").split("\t")
        name, state, rel, page, mode, args = f[0], f[1], f[2], int(f[3]), f[4], f[5:]
        doc = find(pdfs, state, rel)
        pg = doc[page - 1]
        W, H = pg.rect.width, pg.rect.height
        if mode == "crop":
            x0, y0, x1, y1, z = map(float, args)
            pix = pg.get_pixmap(matrix=pymupdf.Matrix(z, z), clip=pymupdf.Rect(x0, y0, x1, y1), alpha=False)
            pix.save(os.path.join(out, name + ".png"))
        elif mode == "text":
            with open(os.path.join(out, name + ".txt"), "w") as t:
                t.write(pg.get_text("text"))
        elif mode == "spans":
            with open(os.path.join(out, name + ".txt"), "w") as t:
                for b in pg.get_text("dict")["blocks"]:
                    for l in b.get("lines", []):
                        for s in l["spans"]:
                            x0, y0, x1, y1 = s["bbox"]
                            print(f"{s['text']!r}\t{s['font']}\t{s['size']:.2f}\t{x0:.2f},{y0:.2f},{x1:.2f},{y1:.2f}", file=t)
        elif mode == "outside":
            z = float(args[0])
            items = []
            for b in pg.get_text("dict")["blocks"]:
                for l in b.get("lines", []):
                    for s in l["spans"]:
                        r = pymupdf.Rect(s["bbox"])
                        if r.x0 < 0 or r.y0 < 0 or r.x1 > W or r.y1 > H:
                            items.append(("span", repr(s["text"]) + " " + s["font"], r))
            for d in pg.get_drawings():
                r = d["rect"]
                if r.x0 < 0 or r.y0 < 0 or r.x1 > W or r.y1 > H:
                    items.append(("drawing", f"{len(d['items'])} items fill={d.get('fill')}", r))
            with open(os.path.join(out, name + ".txt"), "w") as t:
                print(f"page {W:.2f} x {H:.2f}", file=t)
                for i, (k, desc, r) in enumerate(items):
                    print(f"{i}\t{k}\t{desc}\t{r.x0:.2f},{r.y0:.2f},{r.x1:.2f},{r.y1:.2f}", file=t)
                    if i < 6:
                        clip = pymupdf.Rect(max(r.x0 - 150, 0), max(r.y0 - 40, 0), W, min(r.y1 + 40, H))
                        pix = pg.get_pixmap(matrix=pymupdf.Matrix(z, z), clip=clip, alpha=False)
                        pix.save(os.path.join(out, f"{name}-{i}.png"))


if __name__ == "__main__":
    main()
