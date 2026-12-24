# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compressed systems, from the offsets LilyPond gave the staves.

Usage: staffgaps.py COLORED

For each colored run under COLORED, reads grobs.tsv.sys, which color.scm
writes once the pages are laid out: per page and system, the offset of
each staff in the system and the basic distance of its spacing to the next
staff.  Two staves of one system closer than that basic distance mean a
compressed page.  Prints, per run, each such page with its smallest ratio
of distance to basic distance and the count of such gaps.
"""
import collections
import glob
import os
import sys

for path in sorted(glob.glob(os.path.join(sys.argv[1], "*", "*", "*", "grobs.tsv.sys"))):
    lines = collections.defaultdict(list)
    errors = 0
    offset = 0
    last = 0
    for row in open(path, encoding="utf-8"):
        f = row.rstrip("\n").split("\t")
        if f[0] == "book":
            offset = last
            continue
        if f[0] in ("error", "nosystem"):
            errors += 1
            continue
        page = int(f[0]) + offset
        last = max(last, page)
        try:
            bd = float(f[4])
        except ValueError:
            bd = None
        lines[(page, int(f[1]))].append((float(f[2]), bd))
    pages = collections.defaultdict(lambda: [None, 0])
    for (page, _), st in lines.items():
        st.sort(key=lambda t: -t[0])
        for (ya, bd), (yb, _) in zip(st, st[1:]):
            if bd is None:
                continue
            d = ya - yb
            if d < bd - 0.01:
                p = pages[page]
                r = d / bd
                p[0] = r if p[0] is None or r < p[0] else p[0]
                p[1] += 1
    out = [f"{n} ({w:.3f}, {c})" for n, (w, c) in sorted(pages.items())]
    label = os.path.relpath(os.path.dirname(path), sys.argv[1])
    print(f"{label}: {last} pages, {len(out)} compressed, {sum(c for _, c in pages.values())} gaps: "
          f"{', '.join(out) or 'none'}" + (f"; {errors} errors" if errors else ""))
