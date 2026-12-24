# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: tagline.py PIECEDIR
#
# Prints, for each PDF of PIECEDIR, unpacked from the zip files where
# needed, the lines of the last page from "Sheet music from" on, which
# hold the tagline with the footer, and whether U+2022 and any character
# of U+0080 to U+009F occur in its text.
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
        elif f.endswith(".zip"):
            with zipfile.ZipFile(p) as z:
                for m in sorted(z.namelist()):
                    if m.endswith(".pdf"):
                        yield f"{f}/{m}", z.read(m)


for key, data in pdfs(sys.argv[1]):
    doc = pymupdf.open(stream=data, filetype="pdf")
    t = doc[-1].get_text()
    i = t.find("Sheet music from")
    tail = t[i:] if i >= 0 else "(no tagline found)"
    c1 = sorted({f"U+{ord(c):04X}" for c in t if 0x80 <= ord(c) <= 0x9F})
    print(f"== {key}: pages {doc.page_count}, bullet {'\u2022' in t}, C1 {c1}")
    print("   " + " | ".join(l for l in tail.split("\n") if l.strip()))
