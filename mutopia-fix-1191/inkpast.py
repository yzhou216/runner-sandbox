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
with the text of a glyph grob.  Ink of no grob, such as titles, text
pages, and tables of contents, comes span by span: each text span that
ends past the staves, with the right end of its ink and its text.
"""
import collections
import glob
import os
import sys

import shapely

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import scan  # noqa: E402

TOL = 0.5


def text_past(doc, page, cache, end, table):
    """Text spans of no grob whose ink ends past END."""
    fs = scan.page_fonts(doc, page.number, cache)
    out = []
    for span in page.get_texttrace():
        color = span.get("color")
        s = scan.serial_of(color)
        if s in table or scan.is_white(color):
            continue
        f = scan.pick_font(fs.get(span["font"], []), span)
        k = (f.scale if f else 0) * span["size"]
        dx, dy = span["dir"]
        right = None
        for _, gid, (ox, oy), bbox in span["chars"]:
            geom = f.glyph(gid) if f else None
            if geom is not None and geom.is_empty:
                continue
            if geom is not None:
                g = shapely.affinity.affine_transform(geom, [k * dx, k * dy, k * dy, -k * dx, ox, oy])
                x1 = shapely.bounds(g)[2]
            else:
                x1 = bbox[2]
            right = x1 if right is None else max(right, x1)
        if right is not None and right > end + TOL:
            out.append((span["bbox"][1], right, "".join(chr(c[0]) for c in span["chars"])))
    return out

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
            pages.append((page.number + 1, ext, text, page))
        if not ends:
            print(f"{pdf}: no staves")
            continue
        end = ends.most_common(1)[0][0]
        rows = []
        for pno, ext, text, page in pages:
            for y, right, words in text_past(doc, page, cache, end, table):
                rows.append(f"  page {pno}: text at {y:.2f} ends at {right:.2f}, "
                            f"{right - end:.2f} pt past: {words!r}")
            for s, b in sorted(ext.items(), key=lambda kv: kv[1][1]):
                if s not in table or table[s][1] == "StaffSymbol" or b[2] <= end + TOL:
                    continue
                fields = table[s]
                rows.append(f"  page {pno}: {b[0]:.2f} {b[1]:.2f} {b[2]:.2f} {b[3]:.2f}, "
                            f"{b[2] - end:.2f} pt past: {' '.join(fields[1:3])}"
                            + (f" {text[s]!r}" if text.get(s) else ""))
        print(f"{pdf}: {doc.page_count} pages, staves end at {end:.2f}, {len(rows)} grobs and text spans past it")
        print("\n".join(rows))
