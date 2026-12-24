# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: pubpages.py PUBDIR PDFSDIR
#
# Prints the pages of each PDF of the published archives in PUBDIR (zip
# files or PDFs, by piece) and of the engraved PDFs in PDFSDIR (the pdfs
# artifacts, by state), and the size in pixels of each engraved preview.
import sys, os, io, zipfile, struct
import pymupdf


def pdfs(path):
    if path.endswith(".zip"):
        with zipfile.ZipFile(path) as z:
            for n in sorted(z.namelist()):
                if n.endswith(".pdf"):
                    yield n, z.read(n)
    elif path.endswith(".pdf"):
        yield os.path.basename(path), open(path, "rb").read()


for root in sys.argv[1:]:
    for d, _, fs in sorted(os.walk(root)):
        for f in sorted(fs):
            p = os.path.join(d, f)
            for n, data in pdfs(p):
                doc = pymupdf.open(stream=data, filetype="pdf")
                print(os.path.relpath(p, root), n, doc.page_count, sep="\t")
            if f.endswith("-preview.png"):
                w, h = struct.unpack(">II", open(p, "rb").read()[16:24])
                print(os.path.relpath(p, root), "preview", f"{w}x{h}", sep="\t")
