# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compressed pages, by the criterion of the stack.

Usage: staffgaps.py COLORED

A page is compressed if two staves of one system are less than 5 staff
spaces apart edge to edge (from the bottom line of the upper staff to the
top line of the lower one; 9 staff spaces between the middle lines of two
staves of normal size), or if two consecutive systems are less than 8 staff
spaces apart edge to edge (from the bottom line of the last staff of the
upper system to the top line of the first staff of the lower one), with a
tolerance of 0.02 staff spaces.  Staff spaces are those of the global staff
size; the half height of a staff is twice its own staff space.

For each colored run under COLORED, reads grobs.tsv.sys, which color.scm
writes after page breaking: per page and line (system or markup), the
offset of each staff in its system and its staff space, and, where
color.scm wrote them, the offset of each line on the page ("config" rows,
the configuration of the page).  Lines without staves are "nosystem" rows;
two systems are consecutive if their line numbers on the page follow each
other.

The distances come from two sources.  "layout" takes the offsets of the
table; it measures system gaps only where the table has config rows.
"pdf" takes the staves of the colored PDF of the run (five equally spaced
horizontal lines longer than a third of the page width), assigns them in
order from the top to the systems of the table, which lists the number of
staves of each, and measures in staff spaces of the global staff size; a
page whose number of staves differs from the table is counted as
unmatched.  Prints, per run and source, the number of pages and each
compressed page with its smallest staff gap ("s"), its smallest system gap
("y"), and the number of gaps below the limits, and on a line of its own
each borderline page: a gap within PDF precision, 0.0005 staff spaces, of
the counting threshold, 4.98 or 7.98 staff spaces.
"""
import collections
import glob
import os
import sys

import pymupdf

STAFF_LIMIT = 5.0
SYSTEM_LIMIT = 8.0
TOLERANCE = 0.02
BORDERLINE = 0.0005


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


class Pages:
    def __init__(self):
        self.pages = {}
        self.border = []

    def add(self, page, kind, d):
        limit = STAFF_LIMIT if kind == "s" else SYSTEM_LIMIT
        if abs(d - (limit - TOLERANCE)) <= BORDERLINE:
            self.border.append((page, kind, d))
        if d < limit - TOLERANCE:
            p = self.pages.setdefault(page, {"s": None, "y": None, "n": 0})
            p[kind] = d if p[kind] is None or d < p[kind] else p[kind]
            p["n"] += 1

    def report(self, label, npages, extra=""):
        def fmt(n, p):
            parts = [f"{k} {p[k]:.3f}" for k in ("s", "y") if p[k] is not None]
            return f"{n} ({', '.join(parts)}; {p['n']})"
        out = [fmt(n, p) for n, p in sorted(self.pages.items())]
        print(f"{label}: {npages} pages, {len(out)} compressed, "
              f"{sum(p['n'] for p in self.pages.values())} gaps: "
              f"{', '.join(out) or 'none'}{extra}")
        if self.border:
            print(f"{label.rsplit(' ', 1)[0]} borderline {label.rsplit(' ', 1)[-1]}: "
                  + ", ".join(f"{n} ({k} {d:.4f})" for n, k, d in sorted(self.border)))


def edge(ya, ssa, yb, ssb):
    """Distance from the bottom line of the staff at YA to the top line of
    the staff at YB, both downward positions of middle lines."""
    return (yb - 2 * ssb) - (ya + 2 * ssa)


for path in sorted(glob.glob(os.path.join(sys.argv[1], "*", "*", "*", "grobs.tsv.sys"))):
    label = os.path.relpath(os.path.dirname(path), sys.argv[1])
    systems = collections.defaultdict(list)
    config = {}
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
        if f[0] == "config":
            config[(int(f[1]), int(f[2]))] = float(f[3])
            continue
        # Downward offset of the middle line in the system, staff space
        systems[(int(f[0]), int(f[1]))].append((-float(f[2]), float(f[3])))
    npages = max([npages, *(p for p, _ in systems)])
    for st in systems.values():
        st.sort()
    note = f"; {errors} errors" if errors else ""
    if not config:
        note += "; no config rows, no system gaps"
    layout = Pages()
    for (page, lno), st in systems.items():
        for (ya, ssa), (yb, ssb) in zip(st, st[1:]):
            layout.add(page, "s", edge(ya, ssa, yb, ssb))
        nxt = systems.get((page, lno + 1))
        if nxt and (page, lno) in config and (page, lno + 1) in config:
            ya, ssa = st[-1]
            yb, ssb = nxt[0]
            layout.add(page, "y", edge(config[(page, lno)] + ya, ssa,
                                       config[(page, lno + 1)] + yb, ssb))
    layout.report(f"{label} layout", npages, note)
    pdfs = sorted(p for p in glob.glob(os.path.join(os.path.dirname(path), "*.pdf"))
                  if not os.path.basename(p).startswith("real-"))
    if len(pdfs) != 1:
        print(f"{label} pdf: {len(pdfs)} PDFs, not measured")
        continue
    doc = pymupdf.open(pdfs[0])
    pdf = Pages()
    unmatched = []
    for n, page in enumerate(doc, 1):
        lines = sorted(k for k in systems if k[0] == n)
        counts = [len(systems[k]) for k in lines]
        st = pdf_staves(page)
        if sum(counts) != len(st):
            if counts or st:
                unmatched.append(n)
            continue
        if not lines:
            continue
        # Points per staff space of the global staff size, from the first
        # staff of the page
        unit = st[0][1] / systems[lines[0]][0][1]
        drawn = {}
        i = 0
        for k, c in zip(lines, counts):
            drawn[k] = [(y / unit, sp / unit) for y, sp in st[i:i + c]]
            i += c
        for k in lines:
            for (ya, ssa), (yb, ssb) in zip(drawn[k], drawn[k][1:]):
                pdf.add(n, "s", edge(ya, ssa, yb, ssb))
            nk = (k[0], k[1] + 1)
            if nk in drawn:
                ya, ssa = drawn[k][-1]
                yb, ssb = drawn[nk][0]
                pdf.add(n, "y", edge(ya, ssa, yb, ssb))
    pdf.report(f"{label} pdf", doc.page_count,
               f"; {len(unmatched)} unmatched pages: {', '.join(map(str, unmatched))}" if unmatched else "")
