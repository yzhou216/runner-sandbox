# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: tagline.py PIECEDIR
#
# Prints, for each PDF of PIECEDIR, unpacked from the zip files where
# needed, the lines of the tagline or copyright of any page, with the
# typesetter and the footer, and whether U+2022 and any character of
# U+0080 to U+009F occur in its text.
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
    texts = [pg.get_text() for pg in doc]
    t = "".join(texts)
    c1 = sorted({f"U+{ord(c):04X}" for c in t if 0x80 <= ord(c) <= 0x9F})
    print(f"== {key}: pages {doc.page_count}, bullet {chr(0x2022) in t}, C1 {c1}")
    for n, pt in enumerate(texts, 1):
        lines = [l for l in pt.split("\n") if l.strip()]
        for i, l in enumerate(lines):
            if any(w in l for w in ("Sheet music from", "Typeset using", "Reference", "Mutopia-")):
                print(f"   p{n}: " + " | ".join(lines[max(i - 1, 0):i + 3]))
