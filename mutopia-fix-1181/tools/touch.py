# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Objects within LIMIT points of the spans whose text matches REGEX, by
# kind, with the minimum distance of each, excluding the span itself
import re
import sys
sys.path.insert(0, sys.argv[1])
import ink
from shapely.ops import unary_union

path, regex, limit = sys.argv[2], sys.argv[3], float(sys.argv[4])
import pymupdf
for k in range(1, len(pymupdf.open(path)) + 1):
    pg = ink.get_page(path, k)
    spans = {}
    for i, o in enumerate(pg.objs):
        if o[2] is not None and re.search(regex, o[3]):
            spans.setdefault(o[2], []).append(i)
    for si, idx in spans.items():
        g = unary_union([pg.objs[i][1] for i in idx])
        near = []
        for j in pg.tree.query(g.buffer(limit)):
            if j in idx:
                continue
            d = g.distance(pg.objs[j][1])
            if d < limit:
                near.append((d, ink.kind_of(pg.objs[j][0], pg.objs[j][1]), ink.fmt_bounds(pg.objs[j][1])))
        near.sort()
        print(f'p{k} {pg.objs[idx[0]][3]!r} {ink.fmt_bounds(g)}: ' + '; '.join(f'{d:.2f} {kd} {b}' for d, kd, b in near))
