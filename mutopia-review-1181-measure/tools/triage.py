# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Contacts of a contacts.jsonl file that involve a mark, curve, or other
object besides staff lines, stems, beams, note heads, ledger lines, bar
lines, and flags, by PDF and pair of kinds, each listed:
triage.py CONTACTS.jsonl"""
import json
import sys
from collections import Counter, defaultdict

STRUCT = {'HEAD', 'STEM', 'BEAM', 'HBOX', 'LINE', 'STAFF', 'FLAG', 'LEDGER', 'BAR', 'VBOX'}
by = defaultdict(list)
errors = []
for line in open(sys.argv[1]):
    if not line.startswith('{'):
        errors.append(line.rstrip())
        continue
    c = json.loads(line)
    if c['a']['k'] in STRUCT and c['b']['k'] in STRUCT:
        continue
    by[c['pdf']].append(c)
for e in errors:
    print(e[:2000])
for pdf in sorted(by):
    cs = by[pdf]
    kinds = Counter(' / '.join(sorted((c['a']['k'], c['b']['k']))) for c in cs)
    print(f'== {pdf}: {len(cs)}: ' + ', '.join(f'{k} {v}' for k, v in kinds.most_common()))
    for c in cs:
        a, b = c['a'], c['b']
        print(f"   p{c['page']} {a['k']}[{a['text'] or a['n']}] {a['bbox']} / {b['k']}[{b['text'] or b['n']}] {b['bbox']} area {c['area']}")
