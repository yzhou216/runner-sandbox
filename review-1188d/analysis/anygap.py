# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
import json, sys, glob, os
from collections import defaultdict
# Pages where any two vertically consecutive staves of the page (within or across systems) have an outer-line gap under thr staff spaces
thr = float(sys.argv[1]); tol = 0.02
for f in sys.argv[2:]:
    s = json.load(open(f))
    vals = sorted(sp / r for x in s["systems"] for sp, r in zip(x["spacing"], x["rel_ss"]) if sp > 0 and abs(r - 1) < 1e-6)
    ss = vals[len(vals) // 2]
    bypage = defaultdict(list)
    for x in s["systems"]:
        # Use x-range to separate side-by-side material; staves of one page sorted by height
        for m, sp, st in zip(x["mids"], x["spacing"], x["staff"]):
            bypage[x["page"]].append((m, sp, st, x["sys"], x["x0"], x["x1"]))
    within, across = [], []
    for p, l in sorted(bypage.items()):
        l.sort()
        # Merge pieces of one staff at one height
        m2 = []
        for e in l:
            if m2 and abs(e[0] - m2[-1][0]) < 0.5:
                continue
            m2.append(e)
        wmin, amin = 99, 99
        for a, b in zip(m2, m2[1:]):
            g = (b[0] - a[0] - 2 * a[1] - 2 * b[1]) / ss
            if a[3] == b[3]:
                wmin = min(wmin, g)
            else:
                amin = min(amin, g)
        if wmin < thr - tol:
            within.append(p)
        elif amin < thr - tol:
            across.append((p, round(amin, 2)))
    print(os.path.relpath(f, sys.argv[0].rsplit("/bin/", 1)[0] + "/dl/m/o"), "ss", round(ss, 3), "within", within, "across-only", across)
