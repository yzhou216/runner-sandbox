# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: samepages.py OLDDIR NEWDIR
#
# Compares the PDFs of two engravings of one piece (the dist/ftp directory
# of the piece), zip members included.  For each PDF, prints whether the
# page counts match and, for each page, whether the page renders the same
# at 150 dpi; for a page that differs, the box of the differing pixels in
# points and the bottom of the lowest staff line of the page, so that a
# difference that lies wholly below the music shows as "below".
import sys
import os
import io
import zipfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import numpy
import geom

DPI = 150


def pdfs(piecedir):
    """Yield (key, bytes) of each PDF, with zip members as ZIP/MEMBER."""
    for f in sorted(os.listdir(piecedir)):
        p = os.path.join(piecedir, f)
        if not os.path.isfile(p):
            continue
        if f.endswith(".pdf"):
            yield f, open(p, "rb").read()
        elif f.endswith(".zip"):
            with zipfile.ZipFile(p) as z:
                for m in sorted(z.namelist()):
                    if m.endswith(".pdf"):
                        yield f"{f}/{m}", z.read(m)


def render(page):
    pix = page.get_pixmap(dpi=DPI, colorspace=pymupdf.csGRAY, alpha=False)
    return numpy.frombuffer(pix.samples, dtype=numpy.uint8).reshape(pix.height, pix.width)


def main():
    old, new = dict(pdfs(sys.argv[1])), dict(pdfs(sys.argv[2]))
    status = 0
    for key in sorted(set(old) | set(new)):
        if key not in old or key not in new:
            print(f"{key}\tonly in {'new' if key in new else 'old'}")
            status = 1
            continue
        a = pymupdf.open(stream=old[key], filetype="pdf")
        b = pymupdf.open(stream=new[key], filetype="pdf")
        print(f"{key}\tpages {len(a)} {len(b)}")
        if len(a) != len(b):
            status = 1
        for i in range(min(len(a), len(b))):
            ra, rb = render(a[i]), render(b[i])
            if ra.shape == rb.shape and numpy.array_equal(ra, rb):
                print(f"{key}\tpage {i + 1}\tsame")
                continue
            if ra.shape != rb.shape:
                print(f"{key}\tpage {i + 1}\tsize differs")
                status = 1
                continue
            ys, xs = numpy.nonzero(ra != rb)
            k = 72 / DPI
            box = (xs.min() * k, ys.min() * k, (xs.max() + 1) * k, (ys.max() + 1) * k)
            lines = geom.staff_lines(b[i].get_drawings())
            bottom = max((max(s["bottom"] for s in lines) if lines else 0),
                         max((s["bottom"] for s in geom.staff_lines(a[i].get_drawings())), default=0))
            where = "below" if box[1] > bottom else "OVERLAPS"
            if where != "below":
                status = 1
            print(f"{key}\tpage {i + 1}\tdiffers\tbox {box[0]:.2f},{box[1]:.2f},{box[2]:.2f},{box[3]:.2f}"
                  f"\tlowest staff bottom {bottom:.2f}\t{where}")
    sys.exit(status)


if __name__ == "__main__":
    main()
