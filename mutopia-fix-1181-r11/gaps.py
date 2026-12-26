# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Compressed pages of LilyPond PDFs by the exact definition of the
# coordinator (2026-12-25 15:00Z): a page is compressed if two consecutive
# staves of one system have facing outer staff lines less than 5 staff
# spaces apart, or two consecutive systems less than 8, with gaps within
# 0.02 staff spaces of the limit not counted.
#
# Usage: gaps2.py PDF...
#
# Staves are five equally spaced horizontal lines longer than a third of
# the page width.  Two vertically consecutive, horizontally overlapping
# staves belong to one system when a vertical line (a system start bar or
# a span bar) bridges the gap between them.  The gap is measured in the
# larger staff space of the two staves.  Prints, per PDF, each compressed
# page with its tightest gap relative to its limit, and each page with a
# gap within 0.0005 staff spaces of 4.98 or 7.98 as borderline.
import collections
import sys

import pymupdf

TOL = 0.02


def drawings(page):
    hor = collections.defaultdict(list)
    ver = []
    for drawing in page.get_drawings():
        for item in drawing["items"]:
            if item[0] == "l":
                p, q = item[1], item[2]
                if abs(p.y - q.y) < 0.01 and abs(q.x - p.x) > page.rect.width / 3:
                    hor[(round(min(p.x, q.x)), round(max(p.x, q.x)))].append(round(p.y, 2))
                elif abs(p.x - q.x) < 0.5 and abs(q.y - p.y) > 1:
                    ver.append(((p.x + q.x) / 2, min(p.y, q.y), max(p.y, q.y)))
            elif item[0] == "re":
                r = item[1]
                if r.height < 1.0 and r.width > page.rect.width / 3:
                    hor[(round(r.x0), round(r.x1))].append(round((r.y0 + r.y1) / 2, 2))
                elif r.width < 2.0 and r.height > 1:
                    ver.append(((r.x0 + r.x1) / 2, r.y0, r.y1))
            elif item[0] == "qu":
                r = item[1].rect
                if r.width < 2.0 and r.height > 1:
                    ver.append(((r.x0 + r.x1) / 2, r.y0, r.y1))
    return hor, ver


def staves(hor):
    # Five equally spaced lines of one horizontal extent; the lines of two
    # overlapping staves interleave, so each staff is found as an
    # arithmetic progression rather than as five consecutive lines
    result = []
    for (x0, x1), ys in hor.items():
        ys = sorted(set(ys))
        used = set()
        for i, y in enumerate(ys):
            if y in used:
                continue
            for z in ys[i + 1:]:
                step = z - y
                if step > 10:
                    break
                if step < 2 or z in used:
                    continue
                five = [y]
                for k in range(1, 5):
                    m = [w for w in ys if w not in used and abs(w - (y + k * step)) < 0.3]
                    if not m:
                        break
                    five.append(m[0])
                if len(five) == 5:
                    used.update(five)
                    result.append((five[0], five[4], (five[4] - five[0]) / 4, x0, x1))
                    break
    return sorted(result)


def main():
    detail = sys.argv[1] == '--detail'
    paths = sys.argv[2:] if detail else sys.argv[1:]
    for path in paths:
        doc = pymupdf.open(path)
        pages = []
        for n, page in enumerate(doc, 1):
            hor, ver = drawings(page)
            st = staves(hor)
            worst = None
            border = None
            bad = 0
            total = 0
            for i, (top, bottom, ss, x0, x1) in enumerate(st):
                below = [s for s in st[i + 1:] if s[3] < x1 and s[4] > x0]
                if not below:
                    continue
                nxt = below[0]
                lo, hi = max(x0, nxt[3]) - 3, min(x1, nxt[4]) + 1
                same = any(lo <= x <= hi and y0 <= bottom + 0.6 and y1 >= nxt[0] - 0.6 for x, y0, y1 in ver)
                unit = max(ss, nxt[2])
                gap = (nxt[0] - bottom) / unit
                limit = 5 if same else 8
                total += 1
                if abs(gap - (limit - TOL)) <= 0.0005:
                    border = (gap, limit)
                if gap < limit - TOL:
                    bad += 1
                    if worst is None or gap - limit < worst[0] - worst[1]:
                        worst = (gap, limit)
                if detail:
                    print(f"  {path} p{n}: {'staff' if same else 'system'} gap {gap:.2f} ss (limit {limit})")
            if worst:
                kind = 'staves' if worst[1] == 5 else 'systems'
                pages.append(f"{n} ({kind} {worst[0]:.2f} ss, {bad} of {total} gaps)")
            if border:
                kind = 'staves' if border[1] == 5 else 'systems'
                pages.append(f"{n} borderline ({kind} {border[0]:.4f} ss)")
        print(f"{path}: {doc.page_count} pages, compressed: {', '.join(pages) or 'none'}")


main()
