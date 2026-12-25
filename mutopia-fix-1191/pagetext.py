# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Text lines of some pages of a PDF, without the glyphs of Emmentaler.
#
# Usage: pagetext.py PDF PAGE...
#
# Prints, for each page, each text line with the left, top, and right of
# its box, its text, and its font size, sorted from the top.
import sys

import pymupdf

doc = pymupdf.open(sys.argv[1])
for n in map(int, sys.argv[2:]):
    if not 1 <= n <= doc.page_count:
        continue
    print(f"== {sys.argv[1]} page {n}")
    rows = []
    for block in doc[n - 1].get_text("dict")["blocks"]:
        for line in block.get("lines", []):
            if "emmentaler" in line["spans"][0]["font"].lower():
                continue
            text = "".join(s["text"] for s in line["spans"])
            x0, y0, x1, _ = line["bbox"]
            rows.append((round(y0, 1), x0, x1, text, line["spans"][0]["size"]))
    for y0, x0, x1, text, size in sorted(rows):
        print(f"{x0:6.1f} {y0:6.1f} {x1:6.1f} {text[:80]!r} {size:.1f}")
