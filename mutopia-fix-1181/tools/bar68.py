# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Fingerings near the arpeggio of the last page: distance of each to the
# arpeggio and to the nearest bar line, and the pp with its nearest ink
import re
import sys
sys.path.insert(0, sys.argv[1])
import ink
import pymupdf
from shapely.ops import unary_union

path = sys.argv[2]
n = len(pymupdf.open(path))
pg = ink.get_page(path, n)
arp = [i for i, o in enumerate(pg.objs) if 'arpeggio' in o[0].split()[2]] if True else []
A = unary_union([pg.objs[i][1] for i in arp])
x0, y0, x1, y1 = A.bounds
bars = [i for i, o in enumerate(pg.objs) if o[2] is None and ink.kind_of(o[0], o[1]) == 'barline']
print(f'p{n} arpeggio {ink.fmt_bounds(A)}')
for i, o in enumerate(pg.objs):
    if o[2] is None or not re.fullmatch(ink.DIGITS, o[0].split()[2]):
        continue
    gx0, gy0, gx1, gy1 = o[1].bounds
    if gx1 < x0 - 30 or gx0 > x1 + 8 or gy1 < y0 - 10 or gy0 > y1 + 10:
        continue
    db = min((o[1].distance(pg.objs[b][1]), b) for b in bars)
    print(f'  {o[0].split()[2]} {ink.fmt_bounds(o[1])} arpeggio {o[1].distance(A):.2f} barline {db[0]:.2f} {ink.fmt_bounds(pg.objs[db[1]][1])}')
spans = {}
for i, o in enumerate(pg.objs):
    if o[2] is not None and o[3] == '{p}{p}':
        spans.setdefault(o[2], []).append(i)
for si, idx in spans.items():
    tg, res = pg.nearest(idx, k=3)
    print(f'  pp {ink.fmt_bounds(tg)} arpeggio {tg.distance(A):.2f}; nearest ' + '; '.join(f'{d:.2f} {ink.kind_of(pg.objs[j][0], pg.objs[j][1])}' for d, j in res))
