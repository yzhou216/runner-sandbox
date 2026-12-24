# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Contacts of a contacts.jsonl file by PDF and pair of kinds, each listed"""
import json
import sys
from collections import Counter, defaultdict

by = defaultdict(list)
for line in open(sys.argv[1]):
    if not line.startswith('{'):
        print(line.rstrip()[:2000])
        continue
    c = json.loads(line)
    by[c['pdf']].append(c)
for pdf in sorted(by):
    cs = by[pdf]
    kinds = Counter(' / '.join(sorted((c['a']['k'], c['b']['k']))) for c in cs)
    print(f'== {pdf}: {len(cs)} contacts: ' + ', '.join(f'{k} {v}' for k, v in kinds.most_common()))
    for c in cs:
        a, b = c['a'], c['b']
        ta = a['text'] or a['n']
        tb = b['text'] or b['n']
        print(f"   p{c['page']} {a['k']}[{ta}] {a['bbox']} / {b['k']}[{tb}] {b['bbox']} area {c['area']}")
