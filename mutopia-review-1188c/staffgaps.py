# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compressed systems, from the offsets LilyPond gave the staves.

Usage: staffgaps.py COLORED SCAN.tsv...

Reads the S rows (staves on a page) of the scan files and, for each colored
run, grobs.tsv.sys that color.scm wrote: the system of each staff, its
offset in the system, and the basic and minimum distance of the spacing to
the next staff.  Two staves of one system closer than the basic distance
mean a compressed page.  Prints, per PDF, each such page with its smallest
ratio of distance to basic distance, and the count of such gaps.
"""
import collections
import os
import sys

colored = sys.argv[1]
staves = collections.defaultdict(list)
for path in sys.argv[2:]:
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            r = line.rstrip("\n").split("\t")
            if r[0] == "S":
                staves[r[1]].append((int(r[2]), int(r[7])))
            elif r[0] == "P":
                staves.setdefault(r[1], [])
cache = {}


def sysrows(label):
    side = os.path.join(colored, os.path.dirname(label))
    if side not in cache:
        rows = {}
        p = os.path.join(side, "grobs.tsv.sys")
        if os.path.exists(p):
            for line in open(p, encoding="utf-8"):
                f = line.rstrip("\n").split("\t")
                if len(f) == 6:
                    rows[int(f[0])] = f
        cache[side] = rows
    return cache[side]


for label in sorted(staves):
    rows = sysrows(label)
    bypage = collections.defaultdict(lambda: collections.defaultdict(list))
    missing = 0
    for page, serial in staves[label]:
        f = rows.get(serial)
        if not f:
            missing += 1
            continue
        try:
            bd = float(f[4])
        except ValueError:
            bd = None
        bypage[page][f[1]].append((float(f[2]), float(f[3]), bd, f[5]))
    out = []
    total = 0
    for page in sorted(bypage):
        worst, n = None, 0
        for sysid, st in bypage[page].items():
            st.sort(key=lambda t: -t[0])
            for (ya, ssa, bd, md), (yb, ssb, _, _) in zip(st, st[1:]):
                if bd is None:
                    continue
                d = ya - yb
                if d < bd - 0.01:
                    n += 1
                    r = d / bd
                    worst = r if worst is None or r < worst else worst
        if n:
            total += n
            out.append(f"{page} ({worst:.3f}, {n})")
    print(f"{label}: compressed {len(out)} pages, {total} gaps: {', '.join(out) or 'none'}"
          + (f"; {missing} staves without rows" if missing else ""))
