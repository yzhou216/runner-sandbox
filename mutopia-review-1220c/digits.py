# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: digits.py PIECEDIR
#
# For each contact between a staff line and a text or fingering glyph in
# the PDFs of PIECEDIR, prints whether the vertical center of the glyph
# lies inside its staff or outside it, with the point-and-click source of
# the glyph and of the note nearest to it, and the single capital letters of each page (rehearsal
# marks), so that marks missing from a part show.
import sys
import os
import re
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import geom
import measure

piecedir = sys.argv[1]
for key, data in measure.members(piecedir):
    if not key.endswith(".pdf"):
        continue
    doc = pymupdf.open(stream=data, filetype="pdf")
    fonts = geom.FontCache(doc)
    for page in doc:
        letters = [w[4] for w in page.get_text("words") if re.fullmatch(r"[A-H]", w[4])]
        print(f"marks\t{key}\t{page.number + 1}\t{' '.join(letters)}")
        objs, staves, ss, erasers = geom.page_objects(doc, page, fonts.page_fonts(page.number))
        links = measure.page_links(page)
        for c in geom.contacts(objs, measure.TOL, staves):
            a, b = c["a"], c["b"]
            if a["cls"] != "staff":
                a, b = b, a
            if a["cls"] != "staff" or b["cls"] not in ("text", "fing"):
                continue
            x0, y0, x1, y1 = b["geom"].bounds
            cy, cx = (y0 + y1) / 2, (x0 + x1) / 2
            st = [s for s in staves if s["x0"] - 2 <= cx <= s["x1"] + 2
                  and s["top"] - 4 * s["ss"] <= cy <= s["bottom"] + 4 * s["ss"]]
            where = "?"
            if st:
                s = min(st, key=lambda s: 0 if s["top"] <= cy <= s["bottom"] else min(abs(cy - s["top"]), abs(cy - s["bottom"])))
                where = "inside" if s["top"] <= cy <= s["bottom"] else ("above" if cy < s["top"] else "below")
            # Note nearest to the glyph: the link closest in x whose
            # rectangle does not hold the center of the glyph itself
            near = "-"
            best = None
            for r, src in links:
                if r[0] <= cx <= r[2] and r[1] <= cy <= r[3]:
                    continue
                rx, ry = (r[0] + r[2]) / 2, (r[1] + r[3]) / 2
                if abs(rx - cx) <= 8 and abs(ry - cy) <= 40:
                    d = abs(rx - cx) + 0.1 * abs(ry - cy)
                    if best is None or d < best:
                        best, near = d, src
            print(f"digit\t{key}\t{page.number + 1}\t{b['cls']}\t{b['name']}\t{where}\t{x0:.2f},{y0:.2f},{x1:.2f},{y1:.2f}\t{measure.source(b['geom'].bounds, links)}\t{near}")
