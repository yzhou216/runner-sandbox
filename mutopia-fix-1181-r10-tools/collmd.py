# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Write the collision list of a coll.py summary as Markdown list items:
# collmd.py SUMMARY
import re
import sys
from collections import OrderedDict

LABEL = {
    'ACC/SLUR': 'slur on accidental', 'STAFF/TUPLET': 'tuplet number on staff line',
    'HEAD/SLUR': 'slur on note head', 'SLUR/SLUR': 'slur on slur', 'DOT/SLUR': 'slur on dot',
    'DOT/TIE': 'tie on dot', 'HEAD/TIE': 'tie on note head', 'ACC/LEDGER': 'accidental on ledger line',
    'FINGER/STAFF': 'fingering on staff line', 'SCRIPT/SLUR': 'slur through accent',
    'BARLINE/DYN': 'dynamic on bar line', 'SCRIPT/STAFF': 'script on staff line',
    'BARLINE/TEXT': 'text on bar line', 'FINGER/STEM': 'fingering on stem', 'SLUR/STEM': 'slur on stem',
    'SLUR/TIE': 'slur on tie', 'FLAG/SLUR': 'slur on flag', 'LINE/SCRIPT': 'tuplet bracket on prall',
    'HEAD/REST': 'rest on note head', 'LEDGER/REST': 'rest on ledger line', 'ACC/TIE': 'tie on accidental',
    'ACC/REST': 'accidental on rest', 'LINE/STAFF': 'hairpin on staff line', 'LINE/STEM': 'hairpin on stem',
    'BEAM/LINE': 'hairpin on beam', 'DYN/STEM': 'dynamic on stem', 'FLAG/REST': 'rest on flag',
    'REST/STEM': 'rest on stem', 'STEM/TIE': 'tie on stem', 'FLAG/TIE': 'tie on flag',
}
PIECE_LABEL = {
    ('WeckmannM/MWfan', 'LINE/STEM'): 'voice-follower line on stem',
    ('ChopinFF/O10/chopin-op-10-09-wfi', 'SCRIPT/STAFF'): 'marcato on staff line',
    ('JarmanT/Lyngham', 'SCRIPT/STAFF'): 'breath mark on staff line',
    ('SousaJP/TheInvincibleEagle', 'SCRIPT/STAFF'): 'marcato on staff line',
    ('SousaJP/TheLibertyBell', 'SCRIPT/STAFF'): 'marcato on staff line',
}


def pages(s):
    n = [int(x) for x in s.split(',')]
    out, i = [], 0
    while i < len(n):
        j = i
        while j + 1 < len(n) and n[j + 1] == n[j] + 1:
            j += 1
        out.append(f'{n[i]}-{n[j]}' if j > i + 1 else (f'{n[i]}, {n[j]}' if j == i + 1 else f'{n[i]}'))
        i = j + 1
    return ('p. ' if len(n) == 1 else 'pp. ') + ', '.join(out)


rows = OrderedDict()
for line in open(sys.argv[1]):
    m = re.match(r'== (.*)/(a4|let)/([^/]+)\.pdf: (\d+): (.*)', line.strip())
    if not m:
        continue
    piece, sz, f, total, rest = m.groups()
    if re.match(r'[1-8]-', f) or total == '0':
        continue
    items = []
    for it in rest.split('; '):
        k, c, p = re.match(r'(\S+) (\d+) \(p\. ([\d,]+)\)', it).groups()
        items.append((PIECE_LABEL.get((piece, k), LABEL[k]), int(c), pages(p)))
    f = re.sub(r'-(a4|let)$', '', f)
    rows.setdefault(piece, OrderedDict()).setdefault(f, {})[sz] = (int(total), items)


def fmt(items):
    return ', '.join(f'{lab} {c} ({p})' for lab, c, p in items)


def merged(a, l):
    # Both sizes in one list when the kinds and counts agree
    da = {lab: (c, p) for lab, c, p in a[1]}
    dl = {lab: (c, p) for lab, c, p in l[1]}
    if {k: v[0] for k, v in da.items()} != {k: v[0] for k, v in dl.items()}:
        return None
    out = []
    for lab, c, p in a[1]:
        q = dl[lab][1]
        out.append(f'{lab} {c} ({p})' if p == q else f'{lab} {c} ({p} in A4, {q} in letter)')
    return f'A4 and letter {a[0]}: ' + ', '.join(out)


out = []
for piece, files in rows.items():
    parts = []
    for f, sizes in files.items():
        name = f + ' ' if len(files) > 1 else ''
        a, l = sizes.get('a4'), sizes.get('let')
        m = merged(a, l) if a and l else None
        if m:
            parts.append(name + m)
        else:
            parts.append('; '.join(f'{name}{lab} {v[0]}: {fmt(v[1])}' if v else f'{name}{lab} none'
                                          for lab, v in (('A4', a), ('letter', l))))
    out.append(f'- {piece}: ' + '; '.join(parts) + '.')
print('\n'.join(out))
