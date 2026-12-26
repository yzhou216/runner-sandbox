# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Page count, page size, and an MD5 of each page rendered at 100 dpi, so
# that two engravings compare page by page.  Usage: pagehash.py PDF...
import hashlib
import sys

import pymupdf

for path in sys.argv[1:]:
    doc = pymupdf.open(path)
    r = doc[0].rect
    print(f"{path}\t{doc.page_count} pages\t{r.width:.0f}x{r.height:.0f}")
    for page in doc:
        pix = page.get_pixmap(dpi=100, colorspace=pymupdf.csGRAY)
        print(f"{path}\tpage {page.number + 1}\t{hashlib.md5(pix.samples).hexdigest()}")
