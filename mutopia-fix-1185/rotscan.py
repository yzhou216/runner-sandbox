# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: rotscan.py GEOMDIR OUT.tsv PDF...
#
# Scans each page of each PDF with geom.py after turning it so that the
# staves run across the page, as on the sideways pages of the landscape
# pieces, and writes every contact with the source location of the
# nearest point-and-click link of the page (a note, tie, or slur).
import sys
import os
sys.path.insert(0, sys.argv[1])
import pymupdf
import geom

out = open(sys.argv[2], "w")
print("pdf\tpage\tclsA\tnameA\tclsB\tnameB\tarea\tdist\tcx\tcy\tnear", file=out)


def mapping(W, H, rot):
    # Point of the source page to point of the turned page
    if rot == 90:
        return lambda x, y: (y, W - x)
    return lambda x, y: (H - y, x)


for path in sys.argv[3:]:
    src = pymupdf.open(path)
    for page in src:
        W, H = page.rect.width, page.rect.height
        best = None
        for rot in (90, 270):
            dst = pymupdf.open()
            np_ = dst.new_page(width=H, height=W)
            np_.show_pdf_page(np_.rect, src, page.number, rotate=rot)
            # Check the mapping with the first text span
            f = mapping(W, H, rot)
            ok = 0
            for b in page.get_text("dict")["blocks"][:3]:
                for l in b.get("lines", [])[:1]:
                    x0, y0, x1, y1 = l["bbox"]
                    cx, cy = f((x0 + x1) / 2, (y0 + y1) / 2)
                    for b2 in np_.get_text("dict")["blocks"]:
                        for l2 in b2.get("lines", []):
                            a0, b0, a1, b1 = l2["bbox"]
                            if a0 - 1 <= cx <= a1 + 1 and b0 - 1 <= cy <= b1 + 1 and l2["dir"][0] > 0.9:
                                ok += 1
            fonts = geom.FontCache(dst)
            res = geom.page_objects(dst, dst[0], fonts.page_fonts(0))
            score = (len(res[1]), ok)
            if best is None or score > best[0]:
                best = (score, rot, dst, res)
        (nst, ok), rot, dst, (objs, staves, ss, _) = best
        f = mapping(W, H, rot)
        heads = []
        for l in page.get_links():
            uri = l.get("uri") or ""
            if not uri.startswith("textedit://"):
                continue
            p, line, char, _c = uri[len("textedit://"):].rsplit(":", 3)
            r = l["from"]
            xa, ya = f(r.x0, r.y0)
            xb, yb = f(r.x1, r.y1)
            heads.append(((min(xa, xb), min(ya, yb), max(xa, xb), max(ya, yb)),
                          f"{os.path.basename(p)}:{line}:{char}"))
        for c in geom.contacts(objs, 0.05, staves):
            a, b = c["a"], c["b"]
            rx0, ry0, rx1, ry1 = c["reg"]
            cx, cy = (rx0 + rx1) / 2, (ry0 + ry1) / 2
            near = min(heads, key=lambda h: max(h[0][0] - cx, 0, cx - h[0][2]) ** 2
                       + max(h[0][1] - cy, 0, cy - h[0][3]) ** 2, default=(None, ""))[1]
            print(os.path.basename(path), page.number + 1, a["cls"], a["name"], b["cls"], b["name"],
                  f"{c['area']:.4f}", f"{c['dist']:.4f}", f"{cx:.2f}", f"{cy:.2f}", near, sep="\t", file=out)
        print(path, page.number + 1, "rot", rot, "ok", ok, "staves", len(staves), file=sys.stderr)
out.close()
