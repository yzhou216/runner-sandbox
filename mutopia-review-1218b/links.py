# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: links.py PIECEDIR OUT.tsv
#
# Writes the point-and-click links of each PDF of one engraved piece,
# unpacked from the zip files where needed: the page, the rectangle, and
# the textedit URI, which names the file, line, and column of the event
# of the object under the rectangle.
import io
import os
import sys
import zipfile
import pymupdf


def pdfs(piecedir):
    for f in sorted(os.listdir(piecedir)):
        p = os.path.join(piecedir, f)
        if f.endswith(".pdf"):
            yield f, open(p, "rb").read()
        elif f.endswith(".zip"):
            with zipfile.ZipFile(p) as z:
                for m in sorted(z.namelist()):
                    if m.endswith(".pdf"):
                        yield f"{f}/{m}", z.read(m)


def main():
    piecedir, out = sys.argv[1], sys.argv[2]
    with open(out, "w") as f:
        print("key\tpage\tx0\ty0\tx1\ty1\turi", file=f)
        for key, data in pdfs(piecedir):
            doc = pymupdf.open(stream=data, filetype="pdf")
            for page in doc:
                for ln in page.get_links():
                    uri = ln.get("uri") or ln.get("file") or ""
                    r = ln["from"]
                    print(key, page.number + 1, f"{r.x0:.2f}", f"{r.y0:.2f}", f"{r.x1:.2f}", f"{r.y1:.2f}", uri,
                          sep="\t", file=f)
            doc.close()


if __name__ == "__main__":
    main()
