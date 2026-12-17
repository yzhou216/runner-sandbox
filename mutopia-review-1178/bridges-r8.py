# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Find ink that joins two vertically adjacent staves of a page, which shows
# objects of the two staves that touch or overprint each other.
#
# Usage: bridges.py ROOT FILE:PAGE...
#
# FILE is a PDF file under ROOT or a member of a -pdfs.zip under it, as
# gaps-r8.py names it.  Each page is rendered at 288 dpi.  For each pair of
# adjacent staves, the strip between the bottom line of the upper staff and
# the top line of the lower staff is searched for connected ink that
# reaches both of its edges, after the vertical lines that the PDF draws
# (bar lines and span bars) and the left end of the staves (system
# start delimiters) are masked out.  Each such component is printed with
# its horizontal extent in points.
import io
import sys
import zipfile
from pathlib import Path

import numpy
import pymupdf
from scipy import ndimage

ZOOM = 4

sys.path.insert(0, str(Path(__file__).parent))
gaps = {}
exec(compile(Path(__file__).with_name("gaps-r8.py").read_text().replace("\nmain()\n", "\n"),
             "gaps-r8.py", "exec"), gaps)


def open_pdf(root, name):
    if ":" in name:
        path, member = name.split(":", 1)
        data = zipfile.ZipFile(Path(root) / path).read(member)
        return pymupdf.open(stream=io.BytesIO(data), filetype="pdf")
    return pymupdf.open(Path(root) / name)


def bridges(page):
    hor, ver = gaps["lines_of"](page)
    staves = gaps["staves_of"](hor)
    pix = page.get_pixmap(matrix=pymupdf.Matrix(ZOOM, ZOOM), colorspace=pymupdf.csGRAY)
    img = numpy.frombuffer(pix.samples, dtype=numpy.uint8).reshape(pix.height, pix.width).copy()
    # Bar lines and span bars, which the PDF draws as lines; stems are
    # rectangles and stay
    bars = [(it[1].x, min(it[1].y, it[2].y), max(it[1].y, it[2].y), d.get("width") or 0)
            for d in page.get_drawings() for it in d["items"]
            if it[0] == "l" and abs(it[1].x - it[2].x) < 0.01 and abs(it[1].y - it[2].y) > 1]
    for x, y0, y1, w in bars:
        half = int(numpy.ceil((w / 2) * ZOOM)) + 2
        xi = int(round(x * ZOOM))
        img[max(0, int(y0 * ZOOM) - 2):int(y1 * ZOOM) + 3, max(0, xi - half):xi + half + 1] = 255
    found = []
    for a, b in zip(staves, staves[1:]):
        top = int(numpy.ceil(a["bottom"] * ZOOM)) + 3
        bottom = int(numpy.floor(b["top"] * ZOOM)) - 3
        left = int((max(a["x0"], b["x0"]) + 3) * ZOOM)
        right = int(min(a["x1"], b["x1"]) * ZOOM)
        if bottom - top < 3 or right <= left:
            continue
        strip = img[top:bottom, left:right] < 128
        labels, count = ndimage.label(strip, structure=numpy.ones((3, 3)))
        if not count:
            continue
        touching = set(numpy.unique(labels[0])) & set(numpy.unique(labels[-1])) - {0}
        for label in sorted(touching):
            cols = numpy.nonzero((labels == label).any(axis=0))[0]
            found.append((a["bottom"], b["top"], (left + cols[0]) / ZOOM, (left + cols[-1]) / ZOOM))
    return found


def main():
    root = sys.argv[1]
    for item in sys.argv[2:]:
        name, number = item.rsplit(":", 1)
        doc = open_pdf(root, name)
        found = bridges(doc[int(number) - 1])
        detail = " ".join(f"[y {y0:.1f}-{y1:.1f}, x {x0:.1f}-{x1:.1f}]" for y0, y1, x0, x1 in found)
        print(f"{name}\tp{number}\t{len(found)}\t{detail}")


main()
