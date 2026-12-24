# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Contacts of a contacts.jsonl.gz file that are not normal for engraved
music: not staff lines, stems, beams, heads, ledger lines, and bar lines
among themselves, braces, text on text, clef digits, slurs and dashes on
bar lines, ledger lines, staff lines, and stems; one row per contact:
susp.py CONTACTS.jsonl.gz [v]"""
import json, gzip, sys, collections
NORMAL_PAIRS = {('BRACE',), }
def kinds(c): return tuple(sorted((c['a']['k'], c['b']['k'])))
def is_vline(o):
    x0,y0,x1,y1 = o['bbox']; return (x1-x0) < 1.6 and (y1-y0) > 8
def is_hshort(o):
    x0,y0,x1,y1 = o['bbox']; return (y1-y0) < 1.6 and 3 < (x1-x0) < 16
out = collections.defaultdict(list)
for line in gzip.open(sys.argv[1], 'rt'):
    if not line.startswith('{'): continue
    c = json.loads(line)
    a, b = c['a'], c['b']
    k = kinds(c)
    S = {'HEAD','STEM','BEAM','HBOX','LINE','STAFF','FLAG','LEDGER','BAR','VBOX'}
    if a['k'] in S and b['k'] in S: continue
    if 'BRACE' in k: continue
    if k == ('TEXT','TEXT'): continue
    if k == ('CLEF','TEXT'): continue
    other = b if a['k'] in ('CURVE','DASH') else a
    if k in (('CURVE','LINE'), ('DASH','LINE')) and (is_vline(other) or is_hshort(other)): continue
    if k in (('CURVE','STAFF'), ('CURVE','STEM'), ('DASH','STAFF')): continue
    if k == ('DASH','LINE'): continue
    pdf = c['pdf'].split('/', 2)[2]
    key = (pdf, c['page'], k, tuple(round(v) for v in (a['bbox'][:2] if a['k'] not in ('CURVE','DASH','STAFF','LINE') else b['bbox'][:2])))
    out[pdf].append((c['page'], k, a.get('text') or a['n'], [round(v,1) for v in a['bbox']], b.get('text') or b['n'], [round(v,1) for v in b['bbox']], c['area'], key))
for pdf in sorted(out):
    seen = set(); rows = []
    for r in out[pdf]:
        if r[-1] in seen: continue
        seen.add(r[-1]); rows.append(r)
    print('==', pdf, len(rows), dict(collections.Counter('/'.join(r[1]) for r in rows)))
    if len(sys.argv) > 2:
        for r in rows: print('    p%d %s %s %s / %s %s area %s' % (r[0], '/'.join(r[1]), r[2][:30], r[3], r[4][:30], r[5], r[6]))
