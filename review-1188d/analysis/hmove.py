# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
import json, sys
from collections import defaultdict
# Head movement between two scans on given page pairs: hmove.py A B pa:pb ...
a, b = json.load(open(sys.argv[1])), json.load(open(sys.argv[2]))
for spec in sys.argv[3:]:
    pa, pb = map(int, spec.split(":"))
    ha, hb = a["heads"][pa - 1], b["heads"][pb - 1]
    # Match each head to the nearest head of the same origin on the other page, by y band then x
    ga, gb = defaultdict(list), defaultdict(list)
    for o, x, y in ha: ga[o].append((x, y))
    for o, x, y in hb: gb[o].append((x, y))
    dxs = []
    for o in ga:
        for x, y in ga[o]:
            cands = [(abs(y2 - y), abs(x2 - x)) for x2, y2 in gb.get(o, []) if abs(y2 - y) < 0.05]
            if cands:
                dxs.append(min(c[1] for c in cands))
    dxs.sort()
    print(f"A p.{pa} vs B p.{pb}: heads {len(ha)}/{len(hb)}, matched same-y {len(dxs)}, moved >0.01 pt: {sum(d > 0.01 for d in dxs)}, max dx {max(dxs) if dxs else 0:.2f}")
