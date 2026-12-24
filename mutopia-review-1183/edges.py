# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: edges.py PIECEDIR
#
# Prints, for each PDF of PIECEDIR, unpacked from its zip files, each text
# span and each drawing whose box reaches past an edge of the page, with
# the page, the box, and the text.
import sys
import os
import io
import zipfile
import pymupdf


def pdfs(d):
    for f in sorted(os.listdir(d)):
        p = os.path.join(d, f)
        if f.endswith(".pdf"):
            yield f, open(p, "rb").read()
        elif f.endswith("-pdfs.zip"):
            with zipfile.ZipFile(p) as z:
                for m in sorted(z.namelist()):
                    yield f"{f}/{m}", z.read(m)


def main():
    flags = pymupdf.TEXTFLAGS_DICT & ~pymupdf.TEXT_MEDIABOX_CLIP
    for name, data in pdfs(sys.argv[1]):
        doc = pymupdf.open(stream=data, filetype="pdf")
        for page in doc:
            W, H = page.rect.width, page.rect.height
            out = lambda b: b[0] < 0 or b[1] < 0 or b[2] > W or b[3] > H
            for bl in page.get_text("dict", flags=flags)["blocks"]:
                for ln in bl.get("lines", []):
                    for sp in ln["spans"]:
                        if out(sp["bbox"]):
                            print(name, page.number + 1, "text", ",".join(f"{v:.2f}" for v in sp["bbox"]), repr(sp["text"]), sep="\t")
            for dr in page.get_drawings():
                if out(dr["rect"]):
                    print(name, page.number + 1, "drawing", ",".join(f"{v:.2f}" for v in dr["rect"]), "-", sep="\t")


if __name__ == "__main__":
    main()
