# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Find ink right of the staves and past the paper on the pages of PDFs.

Usage: pdfink.py PDFDIR OUT WORD...

For each page of PDFDIR/{a4,let}/*.pdf, write one JSON line with the right
end of its longest staff lines, the drawings and characters that end more
than 0.5 pt right of it or lie partly off the paper, and the boxes of each
WORD that the page holds.  Boxes are in points from the top left.
"""

import glob
import json
import os
import sys

import pymupdf

pdfdir, out, *words = sys.argv[1:]


def box(r):
    return [round(r[0], 2), round(r[1], 2), round(r[2], 2), round(r[3], 2)]


with open(out, "w") as fh:
    for path in sorted(glob.glob(os.path.join(pdfdir, "*", "*.pdf"))):
        paper = os.path.basename(os.path.dirname(path))
        name = os.path.splitext(os.path.basename(path))[0]
        doc = pymupdf.open(path)
        for k, page in enumerate(doc, 1):
            W, H = page.rect.width, page.rect.height
            drawings = page.get_drawings()
            ends = [max(p.x, q.x) for d in drawings for it in d["items"] if it[0] == "l"
                    for p, q in [(it[1], it[2])] if abs(p.y - q.y) < 0.01 and abs(p.x - q.x) > W * 0.3]
            right = max(ends) if ends else None
            far, off = [], []
            for d in drawings:
                r = d["rect"]
                if right is not None and r.x1 > right + 0.5 and r.y0 > 40 and r.y1 < H - 40:
                    far.append({"kind": "drawing", "box": box(r)})
                if r.x0 < 0 or r.y0 < 0 or r.x1 > W or r.y1 > H:
                    off.append({"kind": "drawing", "box": box(r)})
            raw = page.get_text("rawdict")
            for b in raw["blocks"]:
                for line in b.get("lines", []):
                    for span in line["spans"]:
                        for ch in span["chars"]:
                            r = ch["bbox"]
                            item = {"kind": "char", "c": ch["c"], "font": span["font"],
                                    "size": round(span["size"], 2), "box": box(r)}
                            if right is not None and r[2] > right + 0.5 and r[1] > 40 and r[3] < H - 40:
                                far.append(item)
                            if r[0] < 0 or r[2] > W:
                                off.append(item)
            found = {w: [box(r) for r in page.search_for(w)] for w in words}
            fh.write(json.dumps({"paper": paper, "file": name, "page": k, "W": W, "H": H,
                                 "staff_right": right, "far": far[:40], "nfar": len(far),
                                 "off": off[:40], "noff": len(off),
                                 "words": {w: v for w, v in found.items() if v}}) + "\n")
