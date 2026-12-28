# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: probe.py PIECEDIR
# Print each text span of the PDFs of PIECEDIR whose ink runs more than
# 0.5 pt past the right end of the longest staff line of its page, with the
# span's text, font, size, and box, and the words of the page near it.
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
from measure import members

for key, data in members(sys.argv[1]):
    if not key.endswith(".pdf"):
        continue
    doc = pymupdf.open(stream=data, filetype="pdf")
    for n, page in enumerate(doc, start=1):
        ends = [d["rect"].x1 for d in page.get_drawings()
                if d["rect"].width > 150 and d["rect"].height < 1.5]
        if not ends:
            continue
        end = max(ends)
        for span in page.get_texttrace():
            boxes = [pymupdf.Rect(ch[3]) for ch in span["chars"]]
            if not boxes or max(b.x1 for b in boxes) <= end + 0.5:
                continue
            txt = "".join(chr(ch[0]) for ch in span["chars"])
            r = pymupdf.Rect(min(b.x0 for b in boxes), min(b.y0 for b in boxes),
                             max(b.x1 for b in boxes), max(b.y1 for b in boxes))
            near = page.get_textbox(pymupdf.Rect(r.x0 - 120, r.y0 - 2, r.x1 + 5, r.y1 + 2)).replace("\n", " | ")
            print(f"{key}\tp{n}\tstaff_end={end:.2f}\t{txt!r}\t{span['font']}\t{span['size']:.2f}\t"
                  f"{r.x0:.2f},{r.y0:.2f},{r.x1:.2f},{r.y1:.2f}\tnear={near[:160]!r}")
