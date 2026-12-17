#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Gaps between the staves of engraved scores, and compressed pages.

Usage: gaps.py gaps PDF...
       gaps.py compare OLD NEW

gaps: for each page of each PDF, prints the staves grouped into systems,
the gaps between the staves of one system, and the gaps between systems,
in PDF points (bp), from the bottom line of one staff to the top line of
the next.  The natural gaps come from the staff space measured in the
PDF and LilyPond's defaults, which the piece leaves alone: the
staff-staff-spacing of a Staff (basic-distance 9, minimum-distance 8)
and the system-system-spacing of the paper (basic-distance 12,
minimum-distance 8), in staff spaces between the middle lines of two
staves, so 5 and 8 staff spaces between the outer lines at natural
spacing.  A page with a gap below its natural value is compressed; the
gap between the last system of one score and the first of the next is
counted with the gaps between systems although its natural value, from
score-system-spacing and the title of the movement, is larger.

compare: prints, for each page of two PDFs, the number of systems and
staves of each, and whether the staves are at the same positions, to
0.01 pt.

A staff is five equally spaced horizontal lines longer than a quarter of
the width of the page.  A system is the staves that one vertical line at
their left end spans, the SystemStartBar of LilyPond; a staff that no
such line spans is a system of its own, as in a part.
"""

import collections
import statistics
import sys

import pymupdf


def staves(page):
    """Staves of a page as (top, bottom, left, step), top to bottom"""
    ys = collections.defaultdict(lambda: [0, float("inf")])
    for drawing in page.get_drawings():
        for item in drawing["items"]:
            if item[0] == "l":
                p, q = item[1], item[2]
                if abs(p.y - q.y) < 0.01 and abs(q.x - p.x) > 0.25 * page.rect.width:
                    entry = ys[round(p.y, 2)]
                    entry[0] += 1
                    entry[1] = min(entry[1], p.x, q.x)
            elif item[0] == "re":
                r = item[1]
                if r.height < 1.0 and r.width > 0.25 * page.rect.width:
                    entry = ys[round((r.y0 + r.y1) / 2, 2)]
                    entry[0] += 1
                    entry[1] = min(entry[1], r.x0)
    lines = sorted(ys)
    result, i = [], 0
    while i + 4 < len(lines):
        five = lines[i:i + 5]
        steps = [b - a for a, b in zip(five, five[1:])]
        if max(steps) - min(steps) < 0.3 and max(steps) < 10:
            result.append((five[0], five[4], min(ys[y][1] for y in five), statistics.mean(steps)))
            i += 5
        else:
            i += 1
    return result


def systems(page, st):
    """Staves of a page grouped into systems, each a list of indices"""
    if not st:
        return []
    height = statistics.median(b - a for a, b, _, _ in st)
    bars = []
    for drawing in page.get_drawings():
        r = drawing["rect"]
        if r.width < 2 and r.height > 1.5 * height:
            bars.append(r)
    owner = []
    for top, bottom, left, _ in st:
        found = None
        for k, r in enumerate(bars):
            if r.y0 - 1 <= top and r.y1 + 1 >= bottom and r.x0 - 3 <= left <= r.x1 + 3:
                found = (round(r.y0, 1), round(r.y1, 1))
                break
        owner.append(found)
    groups = []
    for n, key in enumerate(owner):
        if key is not None and groups and owner[groups[-1][-1]] == key:
            groups[-1].append(n)
        else:
            groups.append([n])
    return groups


def measure(page):
    st = staves(page)
    groups = systems(page, st)
    within = [st[g[k + 1]][0] - st[g[k]][1] for g in groups for k in range(len(g) - 1)]
    between = [st[b[0]][0] - st[a[-1]][1] for a, b in zip(groups, groups[1:])]
    return st, groups, within, between


def fmt(values):
    return "[" + ", ".join(f"{x:.1f}" for x in values) + "]"


def gaps(paths):
    for path in paths:
        doc = pymupdf.open(path)
        steps = [s[3] for page in doc for s in staves(page)]
        space = statistics.median(steps) if steps else 0.0
        nat_within, nat_between = 5 * space, 8 * space
        min_within, min_between = 4 * space, 4 * space
        print(f"== {path}: {doc.page_count} pages, staff space {space:.3f} bp; "
              f"natural gap {nat_within:.2f} within a system (minimum {min_within:.2f}), "
              f"{nat_between:.2f} between systems (minimum {min_between:.2f})")
        compressed = []
        for n, page in enumerate(doc, 1):
            st, groups, within, between = measure(page)
            sizes = [len(g) for g in groups]
            low_w = [x for x in within if x < nat_within - 0.05]
            low_b = [x for x in between if x < nat_between - 0.05]
            print(f"page {n}: {len(st)} staves in {len(groups)} systems {sizes}; "
                  f"within {fmt(within)}; between {fmt(between)}")
            if low_w or low_b:
                parts = []
                if low_w:
                    parts.append(f"{len(low_w)} of {len(within)} gaps within systems below "
                                 f"{nat_within:.1f}, smallest {min(low_w):.1f}")
                if low_b:
                    parts.append(f"{len(low_b)} of {len(between)} gaps between systems below "
                                 f"{nat_between:.1f}, smallest {min(low_b):.1f}")
                compressed.append(f"{n} ({'; '.join(parts)})")
        print(f"compressed: {len(compressed)} pages: {', '.join(compressed) or 'none'}")
    return 0


def compare(old_path, new_path):
    old, new = pymupdf.open(old_path), pymupdf.open(new_path)
    print(f"== {old_path} ({old.page_count} pages) against {new_path} ({new.page_count} pages)")
    same = []
    for n in range(1, max(old.page_count, new.page_count) + 1):
        a = measure(old[n - 1]) if n <= old.page_count else None
        b = measure(new[n - 1]) if n <= new.page_count else None
        if a and b and [round(s[0], 2) for s in a[0]] == [round(s[0], 2) for s in b[0]]:
            same.append(n)
            continue

        def describe(m):
            return "no page" if m is None else f"{len(m[1])} systems {[len(g) for g in m[1]]}"

        print(f"page {n}: differs: {describe(a)} against {describe(b)}")
    print(f"same staff positions on {len(same)} pages: {same}")
    return 0


if sys.argv[1] == "compare":
    sys.exit(compare(sys.argv[2], sys.argv[3]))
else:
    sys.exit(gaps(sys.argv[2:]))
