# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Nearest object of each kind within LIMIT points of the glyphs whose
# centroid lies in the box X0 Y0 X1 Y1 of page PAGE
import sys
sys.path.insert(0, sys.argv[1])
import ink
from shapely.geometry import box
from shapely.ops import unary_union

path, n, limit = sys.argv[2], int(sys.argv[3]), float(sys.argv[4])
bx = box(*map(float, sys.argv[5:9]))
pg = ink.get_page(path, n)
idx = [i for i, o in enumerate(pg.objs) if o[2] is not None and bx.contains(o[1].centroid)]
g = unary_union([pg.objs[i][1] for i in idx])
print(' '.join(sorted(set(pg.objs[i][0].split()[2] for i in idx))), ink.fmt_bounds(g))
best = {}
for j in pg.tree.query(g.buffer(limit)):
    if j in idx:
        continue
    d = g.distance(pg.objs[j][1])
    if d < limit:
        k = ink.kind_of(pg.objs[j][0], pg.objs[j][1])
        if k not in best or d < best[k][0]:
            best[k] = (d, ink.fmt_bounds(pg.objs[j][1]))
for k, (d, b) in sorted(best.items(), key=lambda t: t[1][0]):
    print(f'  {d:6.2f} {k} {b}')
