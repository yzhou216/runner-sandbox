# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""pages.py OUTDIR PDF...: each page as a grey PNG at 100 dpi."""
import os, sys
import pymupdf

out = sys.argv[1]
os.makedirs(out, exist_ok=True)
for path in sys.argv[2:]:
    doc = pymupdf.open(path)
    stem = os.path.splitext(os.path.basename(path))[0]
    for i, page in enumerate(doc):
        page.get_pixmap(dpi=100, colorspace=pymupdf.csGRAY).save(os.path.join(out, f'{stem}-p{i + 1:02d}.png'))
