# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Ink past the right end of the staves in the colored PDFs of a run.

Usage: inkpast.py SIDE...

SIDE is a directory of wrap.sh: the colored PDFs and grobs.tsv.  The
outlines of glyphs and paths come from scan.py.  The right end of the
staves of a PDF is the most common right end of the ink of its StaffSymbol
grobs.  Prints, for each PDF, that end and each grob other than a
StaffSymbol whose ink ends more than half a point past it: the page, the
extent of its ink, the excess, and the fields of grobs.tsv of the grob,
with the text of a glyph grob.
"""
import collections
import glob
import os
import sys

import shapely

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import scan  # noqa: E402

TOL = 0.5

for side in sys.argv[1:]:
    table = {}
    tpath = os.path.join(side, "grobs.tsv")
    if os.path.exists(tpath):
        with open(tpath, encoding="utf-8", errors="replace") as f:
            for line in f:
                parts = line.rstrip("\n").split("\t")
                if len(parts) >= 8:
                    table[int(parts[0])] = parts
    for pdf in sorted(glob.glob(os.path.join(side, "*.pdf"))):
        if os.path.basename(pdf).startswith("real-"):
            continue
        doc = scan.pymupdf.open(pdf)
        cache = {}
        ends = collections.Counter()
        pages = []
        for page in doc:
            objs = scan.glyph_objects(doc, page, cache) + scan.drawing_objects(page)
            ext = collections.defaultdict(lambda: [1e9, 1e9, -1e9, -1e9])
            for s, g, _, _ in objs:
                x0, y0, x1, y1 = shapely.bounds(g)
                b = ext[-1 if s is None else int(s)]
                b[0] = min(b[0], x0); b[1] = min(b[1], y0); b[2] = max(b[2], x1); b[3] = max(b[3], y1)
            text = collections.defaultdict(str)
            for span in page.get_texttrace():
                s = scan.serial_of(span.get("color"))
                text[-1 if s is None else s] += "".join(chr(c[0]) for c in span["chars"])
            for s, b in ext.items():
                if s in table and table[s][1] == "StaffSymbol":
                    ends[round(b[2], 2)] += 1
            pages.append((page.number + 1, ext, text))
        if not ends:
            print(f"{pdf}: no staves")
            continue
        end = ends.most_common(1)[0][0]
        rows = []
        for pno, ext, text in pages:
            for s, b in sorted(ext.items(), key=lambda kv: kv[1][1]):
                fields = table.get(s, [str(s), "Page" if s not in table else "?"])
                if fields[1] == "StaffSymbol" or b[2] <= end + TOL:
                    continue
                rows.append(f"  page {pno}: {b[0]:.2f} {b[1]:.2f} {b[2]:.2f} {b[3]:.2f}, "
                            f"{b[2] - end:.2f} pt past: {' '.join(fields[1:3])}"
                            + (f" {text[s]!r}" if text.get(s) else ""))
        print(f"{pdf}: {doc.page_count} pages, staves end at {end:.2f}, {len(rows)} grobs past it")
        print("\n".join(rows))
