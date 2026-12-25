# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Staves that run past the right margin in LilyPond PDFs.
#
# Usage: overrun.py PDF...
#
# Finds the staves of each page as gaps.py does, takes the most common
# right end of the staves of the PDF as the margin, and prints each staff
# that ends more than half a point past it: the page, the top of the staff,
# its right end, the excess in points, and the bar number printed nearest
# above it on the left of the page, which numbers the first bar of its
# system.
import collections
import sys

import pymupdf


def staves(page):
    lines = collections.defaultdict(list)
    for drawing in page.get_drawings():
        for item in drawing["items"]:
            if item[0] == "l":
                p, q = item[1], item[2]
                if abs(p.y - q.y) < 0.01 and abs(q.x - p.x) > page.rect.width / 3:
                    lines[(round(min(p.x, q.x)), round(max(p.x, q.x), 2))].append(round(p.y, 2))
            elif item[0] == "re":
                r = item[1]
                if r.height < 1.0 and r.width > page.rect.width / 3:
                    lines[(round(r.x0), round(r.x1, 2))].append(round((r.y0 + r.y1) / 2, 2))
    result = []
    for (x0, x1), ys in lines.items():
        ys = sorted(set(ys))
        i = 0
        while i + 4 < len(ys):
            five = ys[i:i + 5]
            steps = [b - a for a, b in zip(five, five[1:])]
            if max(steps) - min(steps) < 0.3 and max(steps) < 10:
                result.append((five[0], x1))
                i += 5
            else:
                i += 1
    return sorted(result)


def bar_numbers(page):
    out = []
    for block in page.get_text("dict")["blocks"]:
        for line in block.get("lines", []):
            text = "".join(s["text"] for s in line["spans"]).strip()
            if text.isdigit() and line["bbox"][0] < 60:
                out.append((line["bbox"][3], text))
    return sorted(out)


for path in sys.argv[1:]:
    doc = pymupdf.open(path)
    pages = [(n, staves(page), bar_numbers(page)) for n, page in enumerate(doc, 1)]
    ends = collections.Counter(x1 for _, st, _ in pages for _, x1 in st)
    if not ends:
        print(f"{path}: no staves")
        continue
    margin = ends.most_common(1)[0][0]
    rows = []
    for n, st, bars in pages:
        for top, x1 in st:
            if x1 > margin + 0.5:
                above = [t for y, t in bars if y <= top]
                rows.append(f"  page {n} staff at {top:.1f}: ends at {x1:.2f}, "
                            f"{x1 - margin:.2f} pt past, bar {above[-1] if above else '-'}")
    print(f"{path}: {doc.page_count} pages, margin {margin:.2f}, {len(rows)} staves past it")
    print("\n".join(rows))
