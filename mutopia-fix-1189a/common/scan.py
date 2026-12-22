# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Collision scan of a range of pages of one PDF with collide.py, with the
# source of each contact from the point-and-click links of the PDF.
#
# Usage: scan.py OUT.tsv LABEL PDF FIRST LAST
#
# Writes the rows of collide.py for pages FIRST to LAST (1-based) of PDF,
# labelled LABEL, each followed by a column with the textedit links whose
# rectangles meet the contact, as FILE:LINE:COLUMN separated by spaces,
# where FILE is the path of the link after its last "/src/" or "-lys/".
import importlib.util
import io
import os
import re
import sys

import pymupdf

here = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("collide", os.path.join(here, "collide.py"))
collide = importlib.util.module_from_spec(spec)
argv = sys.argv
spec.loader.exec_module(collide)
out, label, path, first, last = argv[1], argv[2], argv[3], int(argv[4]), int(argv[5])

doc = pymupdf.open(path)
last = min(last, doc.page_count)


def short(uri):
    m = re.match(r"textedit://(.*):(\d+):(\d+):(\d+)$", uri)
    if not m:
        return uri
    f = m.group(1)
    for sep in ("/src/", "-lys/"):
        if sep in f:
            f = f.rsplit(sep, 1)[1]
    return f"{f}:{m.group(2)}:{m.group(3)}"


class Pages:
    # The pages of doc from first to last, for collide.check, which also
    # reads the fonts of the document
    def __iter__(self):
        for n in range(first - 1, last):
            yield doc[n]

    def __getattr__(self, name):
        return getattr(doc, name)


buf = io.StringIO()
collide.check(label, Pages(), None, {}, buf)
links = {}
with open(out, "w") as log:
    for row in buf.getvalue().splitlines():
        cols = row.split("\t")
        pno = int(cols[1][1:])
        if pno not in links:
            links[pno] = [(pymupdf.Rect(l["from"]), short(l.get("uri", "")))
                          for l in doc[pno - 1].get_links() if l.get("uri", "").startswith("textedit:")]
        x0, y0, x1, y1 = map(float, cols[4].split(","))
        r = pymupdf.Rect(x0 - 0.5, y0 - 0.5, x1 + 0.5, y1 + 0.5)
        hits = sorted({u for lr, u in links[pno] if lr.intersects(r)})
        print(row + "\t" + " ".join(hits[:8]), file=log)
