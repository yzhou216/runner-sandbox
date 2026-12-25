# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: render.py PDFS LIST OUTDIR
#
# Renders the pages that LIST names, one per line as "STATE PIECE KEY PAGE
# ZOOM", from the PDFs of PDFS/STATE/dist/ftp/PIECE, where KEY is a PDF
# name or ZIP/MEMBER as in contacts.tsv, to OUTDIR/STATE.KEY.pPAGE.png.
import os
import sys
import zipfile
import pymupdf


def main():
    root, listing, outdir = sys.argv[1:4]
    os.makedirs(outdir, exist_ok=True)
    for line in open(listing):
        parts = line.split()
        if len(parts) < 5 or line.startswith("#"):
            continue
        state, piece, key, page, zoom = parts[:5]
        base = os.path.join(root, state, "dist", "ftp", piece)
        if "/" in key:
            zname, member = key.split("/", 1)
            path = os.path.join(base, zname)
            if not os.path.exists(path):
                print(f"missing {state} {key}")
                continue
            with zipfile.ZipFile(path) as z:
                data = z.read(member)
        else:
            path = os.path.join(base, key)
            if not os.path.exists(path):
                print(f"missing {state} {key}")
                continue
            data = open(path, "rb").read()
        doc = pymupdf.open(stream=data, filetype="pdf")
        pix = doc[int(page) - 1].get_pixmap(matrix=pymupdf.Matrix(float(zoom), float(zoom)))
        pix.save(os.path.join(outdir, f"{state}.{key.replace('/', '_')}.p{page}.png"))


if __name__ == "__main__":
    main()
