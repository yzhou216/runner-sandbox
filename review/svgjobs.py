# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Print the arguments of svgink.py for the SVG pages of each PDF of a
build, one per line, and report PDFs whose page count differs from the
number of their SVG pages.

Usage: svgjobs.py WORK RESULTS
"""

import os
import re
import sys

import pymupdf

work, res = sys.argv[1:3]
report = []
for paper in ("a4", "let"):
    pdfdir = os.path.join(work, "new", "pdf", paper)
    svgdir = os.path.join(work, "svg", paper)
    svgs = sorted(os.listdir(svgdir)) if os.path.isdir(svgdir) else []
    for root, _, names in os.walk(pdfdir):
        for n in sorted(names):
            if not n.endswith(".pdf"):
                continue
            rel = os.path.relpath(os.path.join(root, n), pdfdir)
            base = rel[:-4]
            b = os.path.basename(base)
            pages = []
            for s in svgs:
                if s == b + ".svg":
                    pages.append((1, s))
                else:
                    m = re.fullmatch(re.escape(b) + r"-(\d+)\.svg", s)
                    if m:
                        pages.append((int(m.group(1)), s))
            pages.sort()
            npdf = pymupdf.open(os.path.join(root, n)).page_count
            if npdf != len(pages):
                report.append(f"{paper} {base}: {npdf} PDF pages, {len(pages)} SVG pages")
            for k, (_, s) in enumerate(pages, 1):
                print(f"{paper}:{base}:{k}:{os.path.join(svgdir, s)}")
open(os.path.join(res, "svgjobs.txt"), "w").write("\n".join(report) + "\n")
