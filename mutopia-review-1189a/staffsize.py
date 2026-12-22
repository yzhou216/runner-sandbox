# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Staff sizes of PDFs, from the staves that gaps.py finds.
#
# Usage: staffsize.py GAPS.PY PDF...
#
# Prints, for each PDF, its page count and its most common staff sizes in
# points (four staff spaces) with the number of staves of each size.
import collections
import sys

import pymupdf

source = open(sys.argv[1]).read().split("status = 0")[0]
names = {}
exec(source, names)
for path in sys.argv[2:]:
    doc = pymupdf.open(path)
    sizes = collections.Counter()
    for page in doc:
        for staff in names["staves"](page):
            sizes[round(staff[2] * 4, 1)] += 1
    common = sorted(sizes.items(), key=lambda item: -item[1])[:4]
    print(path, doc.page_count, "pages; staff sizes (pt, count):", common)
