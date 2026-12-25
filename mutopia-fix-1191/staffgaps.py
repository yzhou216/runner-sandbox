# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compressed pages: staves of one system closer than their basic distance.

Usage: staffgaps.py COLORED

For each colored run under COLORED, reads grobs.tsv.sys, which color.scm
writes after page breaking: per page and system, the offset of each staff
in the system, its staff space, and the basic distance of its spacing to
the next staff, in staff spaces.  Two staves of one system closer than the
basic distance of the upper one mean that LilyPond compressed the page.
The spacing reads as unset at that point, so a staff without a basic
distance takes 9 staff spaces, the default basic distance of
staff-staff-spacing, which none of the editions changes.

The distances come from two sources.  "layout" takes the offsets of the
table.  "pdf" takes the staves of the colored PDF of the run (five equally
spaced horizontal lines longer than a third of the page width), assigns
them in order from the top to the systems of the table, which lists the
number of staves of each, and measures the distance of their middle lines
in staff spaces of the layout; a page whose number of staves differs from
the table is counted as unmatched.  Prints, per run and source, the number
of pages and each compressed page with its smallest ratio of distance to
basic distance and its number of such gaps.
"""
import collections
import glob
import os
import sys

import pymupdf

# Default basic distance of staff-staff-spacing, in staff spaces
DEFAULT_BD = 9.0

def pdf_staves(page):
    lines = collections.defaultdict(list)
    for drawing in page.get_drawings():
        for item in drawing["items"]:
            if item[0] == "l":
                p, q = item[1], item[2]
                if abs(p.y - q.y) < 0.01 and abs(q.x - p.x) > page.rect.width / 3:
                    lines[(round(min(p.x, q.x)), round(max(p.x, q.x)))].append(round(p.y, 2))
            elif item[0] == "re":
                r = item[1]
                if r.height < 1.0 and r.width > page.rect.width / 3:
                    lines[(round(r.x0), round(r.x1))].append(round((r.y0 + r.y1) / 2, 2))
    result = []
    for ys in lines.values():
        ys = sorted(set(ys))
        i = 0
        while i + 4 < len(ys):
            five = ys[i:i + 5]
            steps = [b - a for a, b in zip(five, five[1:])]
            if max(steps) - min(steps) < 0.3 and max(steps) < 10:
                result.append((five[2], (five[4] - five[0]) / 4))
                i += 5
            else:
                i += 1
    return sorted(result)


def report(label, pages, npages, extra=""):
    out = [f"{n} ({w:.3f}, {c})" for n, (w, c) in sorted(pages.items())]
    print(f"{label}: {npages} pages, {len(out)} compressed, "
          f"{sum(c for _, c in pages.values())} gaps: {', '.join(out) or 'none'}{extra}")


def add(pages, page, d, bd):
    if d < bd - 0.01:
        p = pages.setdefault(page, [None, 0])
        r = d / bd
        p[0] = r if p[0] is None or r < p[0] else p[0]
        p[1] += 1


for path in sorted(glob.glob(os.path.join(sys.argv[1], "*", "*", "*", "grobs.tsv.sys"))):
    label = os.path.relpath(os.path.dirname(path), sys.argv[1])
    systems = collections.defaultdict(list)
    errors = 0
    npages = 0
    for row in open(path, encoding="utf-8"):
        f = row.rstrip("\n").split("\t")
        if f[0] == "error":
            errors += 1
            continue
        if f[0] == "nosystem":
            npages = max(npages, int(f[1]))
            continue
        try:
            bd = float(f[4])
        except ValueError:
            bd = DEFAULT_BD
        systems[(int(f[0]), int(f[1]))].append((float(f[2]), float(f[3]), bd))
    npages = max([npages, *(p for p, _ in systems)])
    note = f"; {errors} errors" if errors else ""
    layout = {}
    for (page, _), st in systems.items():
        st.sort(key=lambda t: -t[0])
        for (ya, _, bd), (yb, _, _) in zip(st, st[1:]):
            if bd is not None:
                add(layout, page, ya - yb, bd)
    report(f"{label} layout", layout, npages, note)
    pdfs = sorted(p for p in glob.glob(os.path.join(os.path.dirname(path), "*.pdf"))
                  if not os.path.basename(p).startswith("real-"))
    if len(pdfs) != 1:
        print(f"{label} pdf: {len(pdfs)} PDFs, not measured")
        continue
    doc = pymupdf.open(pdfs[0])
    pdf = {}
    unmatched = []
    for n, page in enumerate(doc, 1):
        lines = sorted(k for k in systems if k[0] == n)
        counts = [len(systems[k]) for k in lines]
        st = pdf_staves(page)
        if sum(counts) != len(st):
            if counts or st:
                unmatched.append(n)
            continue
        i = 0
        for k, c in zip(lines, counts):
            table = sorted(systems[k], key=lambda t: -t[0])
            drawn = st[i:i + c]
            i += c
            # Points per staff space of the layout, from the first staff
            unit = drawn[0][1] / table[0][1]
            for (ya, _), (yb, _), (_, _, bd) in zip(drawn, drawn[1:], table):
                if bd is not None:
                    add(pdf, n, (yb - ya) / unit, bd)
    report(f"{label} pdf", pdf, doc.page_count,
           f"; {len(unmatched)} unmatched pages: {', '.join(map(str, unmatched))}" if unmatched else "")
