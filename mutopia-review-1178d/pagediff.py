# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: pagediff.py PARENTDIR STATEDIR OUT.tsv CROPPREFIX
#
# Renders each page of each PDF of two engravings of one piece (the
# dist/ftp directories, zip members included) at 2x in gray, and writes
# for each page whether it differs and the box of the pixels that differ,
# in points.  For each page that differs, writes CROPPREFIX-KEY-PAGE.png
# with the box, 20 pt wider on each side, from the parent above and from
# the state below.
import io
import os
import sys
import zipfile
import pymupdf
import numpy as np
from PIL import Image

Z = 2


def pdfs(piecedir):
    out = {}
    for f in sorted(os.listdir(piecedir)):
        p = os.path.join(piecedir, f)
        if f.endswith(".pdf"):
            out[f] = open(p, "rb").read()
        elif f.endswith(".zip"):
            with zipfile.ZipFile(p) as z:
                for m in sorted(z.namelist()):
                    if m.endswith(".pdf"):
                        out[f"{f}/{m}"] = z.read(m)
    return out


def render(page):
    pix = page.get_pixmap(matrix=pymupdf.Matrix(Z, Z), colorspace=pymupdf.csGRAY, alpha=False)
    return np.frombuffer(pix.samples, dtype=np.uint8).reshape(pix.height, pix.width)


def main():
    pa, pb, out, prefix = sys.argv[1:5]
    A, B = pdfs(pa), pdfs(pb)
    with open(out, "w") as f:
        print("key\tpage\tstatus\tx0\ty0\tx1\ty1", file=f)
        for key in sorted(set(A) | set(B)):
            if key not in A or key not in B:
                print(key, 0, "only-" + ("parent" if key in A else "state"), "", "", "", "", sep="\t", file=f)
                continue
            da = pymupdf.open(stream=A[key], filetype="pdf")
            db = pymupdf.open(stream=B[key], filetype="pdf")
            if len(da) != len(db):
                print(key, 0, f"pages {len(da)} {len(db)}", "", "", "", "", sep="\t", file=f)
            for i in range(min(len(da), len(db))):
                ra, rb = render(da[i]), render(db[i])
                if ra.shape != rb.shape:
                    print(key, i + 1, "size", "", "", "", "", sep="\t", file=f)
                    continue
                d = np.argwhere(ra != rb)
                if len(d) == 0:
                    print(key, i + 1, "same", "", "", "", "", sep="\t", file=f)
                    continue
                y0, x0 = d.min(axis=0)
                y1, x1 = d.max(axis=0)
                print(key, i + 1, "differ", f"{x0 / Z:.1f}", f"{y0 / Z:.1f}", f"{(x1 + 1) / Z:.1f}", f"{(y1 + 1) / Z:.1f}", sep="\t", file=f)
                m = 20 * Z
                h, w = ra.shape
                cy0, cy1, cx0, cx1 = max(0, y0 - m), min(h, y1 + m), max(0, x0 - m), min(w, x1 + m)
                ca, cb = ra[cy0:cy1, cx0:cx1], rb[cy0:cy1, cx0:cx1]
                im = Image.fromarray(np.vstack([ca, np.full((4, ca.shape[1]), 0, np.uint8), cb]))
                name = key.replace("/", "_")
                im.save(f"{prefix}-{name}-{i + 1}.png", optimize=True)
            da.close()
            db.close()


if __name__ == "__main__":
    main()
