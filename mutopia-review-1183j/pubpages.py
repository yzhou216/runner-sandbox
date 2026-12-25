# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: pubpages.py PIECE DIR
#
# Prints the page count of each PDF in DIR, .pdf files and the members of
# .zip files, one per line.
import io
import os
import sys
import zipfile
import pymupdf


def main():
    piece, d = sys.argv[1:3]
    for f in sorted(os.listdir(d)):
        p = os.path.join(d, f)
        if f.endswith(".pdf"):
            items = [(f, open(p, "rb").read())]
        elif f.endswith(".zip"):
            with zipfile.ZipFile(p) as z:
                items = [(f"{f}/{m}", z.read(m)) for m in sorted(z.namelist()) if m.endswith(".pdf")]
        else:
            continue
        for k, data in items:
            doc = pymupdf.open(stream=data, filetype="pdf")
            print(f"{piece}\t{k}\t{doc.page_count}")
            doc.close()


if __name__ == "__main__":
    main()
