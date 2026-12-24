# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: findtext.py PIECEDIR WORD...
#
# Prints, for each PDF of PIECEDIR and each occurrence of each WORD, the
# page, the box, and the point-and-click links of the objects within
# 40 pt left and 12 pt above or below, nearest first.
import sys
import os
import re
import pymupdf


def main():
    d, words = sys.argv[1], sys.argv[2:]
    for f in sorted(os.listdir(d)):
        if not f.endswith(".pdf"):
            continue
        doc = pymupdf.open(os.path.join(d, f))
        for pno, page in enumerate(doc, 1):
            links = [(l["from"], re.sub(r"^.*?/tmp\.[^/]+/(?:ly|src)/[^/]+/", "", l.get("uri", ""))) for l in page.get_links() if l.get("uri", "").startswith("textedit:")]
            for w in words:
                for r in page.search_for(w):
                    near = sorted(
                        (abs(lr.x0 - r.x0) + abs((lr.y0 + lr.y1) / 2 - (r.y0 + r.y1) / 2), u)
                        for lr, u in links
                        if r.x0 - 40 <= lr.x0 <= r.x1 + 5 and abs((lr.y0 + lr.y1) / 2 - (r.y0 + r.y1) / 2) <= 12
                    )[:3]
                    print(f"{f}\t{pno}\t{w}\t{r.x0:.1f},{r.y0:.1f},{r.x1:.1f},{r.y1:.1f}\t" + " | ".join(f"{u} ({dd:.0f})" for dd, u in near))


if __name__ == "__main__":
    main()
