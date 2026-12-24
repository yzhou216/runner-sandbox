# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Largest coordinate change between the objects that scan2.py diff lists
# only in A and only in B, matched by kind and name in order: diffmax.py
# DIFF_OUTPUT
import ast
import sys

a, b = [], []
for line in open(sys.argv[1]):
    s = line.strip()
    if s.startswith('A (') or s.startswith('B ('):
        t = ast.literal_eval(s[2:])
        (a if s[0] == 'A' else b).append(t)
worst = 0.0
unmatched = 0
used = set()
for t in a:
    best = None
    for i, u in enumerate(b):
        if i in used or u[:3] != t[:3]:
            continue
        d = max(abs(x - y) for x, y in zip(t[3:], u[3:]))
        if best is None or d < best[0]:
            best = (d, i)
    if best is None:
        unmatched += 1
    else:
        used.add(best[1])
        worst = max(worst, best[0])
print(f'pairs {len(used)} unmatched {unmatched + len(b) - len(used)} max {worst:.2f}')
