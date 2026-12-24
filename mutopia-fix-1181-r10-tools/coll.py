# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Collisions of a contacts.jsonl file of scan2.py, from a build with the
colours of colors.ly: each contact of two marks that is not normal for
engraved music, with ties, slurs, and phrasing slurs told apart by
colour, counted once per pair of marks (a glyph span or a drawing, its
fill and stroke taken together):

  coll.py CONTACTS.jsonl summary    count of each kind per PDF, with pages
  coll.py CONTACTS.jsonl list       each collision
  coll.py CONTACTS.jsonl json       each collision as JSON

Normal, and not counted: note heads, stems, beams, flags, staff lines,
ledger lines, bar lines, and the boxes that LilyPond draws for them,
among themselves; braces; a slur, tie, phrasing slur, or dashed line on
a staff line, ledger line, or bar line; a slur end at a stem (scan2.py);
a fingering, string number, tuplet number, or other digit inside a staff
on a line of that staff; a clef and the digit that it carries; glyphs of
one line of text on each other; and two copies of one glyph at the same
place, as when two voices print the same dot or accidental."""
import json
import re
import sys
from collections import defaultdict

COLOURS = {'cc0000': 'TIE', '009900': 'SLUR', '009999': 'PSLUR', '0000cc': 'FINGER',
           '9900cc': 'STRNUM', 'cc6600': 'TUPLET'}
STRUCT = {'HEAD', 'STEM', 'BEAM', 'FLAG', 'STAFF', 'LEDGER', 'BARLINE', 'BAR', 'VBOX', 'HBOX'}
CURVES = {'TIE', 'SLUR', 'PSLUR', 'CURVE'}
LINES = {'STAFF', 'LEDGER', 'BARLINE', 'BAR'}
DIGITS = {'FINGER', 'STRNUM', 'TUPLET', 'DIGIT'}
DIGIT_NAMES = {'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine'}


def cls(o):
    k, col = o['k'], o.get('col')
    if col in COLOURS:
        c = COLOURS[col]
        if c in ('TIE', 'SLUR', 'PSLUR'):
            return c if k in ('CURVE', 'LINE', 'HBOX', 'VBOX', 'STEM') else c
        return c
    x0, y0, x1, y1 = o['bbox']
    w, h = x1 - x0, y1 - y0
    if k == 'LINE':
        if w < 4 and h >= 8:
            return 'BARLINE'
        if h < 1.6 and 3 < w < 24:
            return 'LEDGER'
        return 'LINE'
    if k in ('TEXT', 'MGLYPH', 'DIGIT'):
        base = o['n'].split('.')[-1]
        if base in DIGIT_NAMES or re.fullmatch(r'\d', o['text'] or ''):
            if k == 'DIGIT' or (k == 'TEXT' and re.fullmatch(r'[\dIVXivx]+', o['text'] or '')):
                return 'DIGIT'
    return k


def same_place(a, b, tol=0.05):
    return a['n'] == b['n'] and all(abs(u - v) <= tol for u, v in zip(a['bbox'], b['bbox']))


def joint(a, b, at):
    """Contact of two lines at an end of each, as where a pedal bracket
    turns or a staff line ends in a cap"""
    ax0, ay0, ax1, ay1 = at
    if ax1 - ax0 > 1.2 or ay1 - ay0 > 1.2:
        return False
    at_end = lambda o: min(abs(o['bbox'][0] - ax0), abs(o['bbox'][2] - ax1)) <= 0.3
    return at_end(a) and at_end(b)


def mmrest(line, other):
    """Bar of a multi-measure rest: a thick horizontal line on a staff line
    or between the end strokes of the rest"""
    x0, y0, x1, y1 = line['bbox']
    if not (2.5 < y1 - y0 < 4.2 and x1 - x0 >= 10):
        return False
    ox0, oy0, ox1, oy1 = other['bbox']
    if other['k'] == 'STAFF':
        return abs((y0 + y1) / 2 - (oy0 + oy1) / 2) < 0.3
    return other['k'] == 'BAR' and oy0 <= y0 and y1 <= oy1 and \
        min(abs(ox1 - x0), abs(ox0 - x1)) <= 0.3


def normal(a, b, ca, cb, at):
    pair = {ca, cb}
    if pair in ({'SLUR', 'STEM'}, {'PSLUR', 'STEM'}):
        # Slur end at a stem: the contact within 4 points of an end, or
        # within 8 points where the slur also touches a note head on
        # that stem
        c, st = (a, b) if ca in ('SLUR', 'PSLUR') else (b, a)
        d = min(abs(at[0] - c['bbox'][0]), abs(c['bbox'][2] - at[2]))
        if d <= 4:
            return True
        if d <= 8 and any(abs(h[2] - st['bbox'][0]) <= 1 or abs(h[0] - st['bbox'][2]) <= 1
                          for h in HEADS.get((PDF[0], PAGE[0], tuple(c['bbox'])), ())):
            return True
    if pair <= {'LINE', 'STAFF', 'BARLINE', 'LEDGER'} and joint(a, b, at):
        return True
    if pair == {'LINE', 'STAFF'} or pair == {'LINE', 'BAR'}:
        line, other = (a, b) if ca == 'LINE' else (b, a)
        if mmrest(line, other):
            return True
        if other['k'] == 'STAFF' and abs(line['bbox'][1] - other['bbox'][1]) < 0.15 and \
                abs(line['bbox'][3] - other['bbox'][3]) < 0.15:
            return True
    if ca in STRUCT and cb in STRUCT:
        return True
    if 'BRACE' in pair:
        return True
    if pair & CURVES and pair - CURVES <= LINES and len(pair - CURVES) == 1:
        return True
    if 'DASH' in pair and (pair - {'DASH'}) <= LINES | {'LINE', 'STEM', 'DASH'}:
        return True
    if pair & DIGITS and pair - DIGITS == {'STAFF'}:
        d = a if ca in DIGITS else b
        return bool(d.get('inside'))
    if pair == {'CLEF', 'TEXT'} or pair == {'CLEF', 'DIGIT'}:
        return True
    if ca == cb and ca in ('TEXT', 'DIGIT'):
        # Glyphs of one line of text
        ay0, ay1, by0, by1 = a['bbox'][1], a['bbox'][3], b['bbox'][1], b['bbox'][3]
        ov = min(ay1, by1) - max(ay0, by0)
        return ov > 0.5 * min(ay1 - ay0, by1 - by0)
    if same_place(a, b):
        return True
    return False


def mark(o, c, page):
    """Identity of the mark of object o: its span, or the drawing itself"""
    if o.get('span') is not None and c not in ('TEXT',):
        return ('span', page, o['span'], c)
    if o.get('span') is not None:
        return ('span', page, o['span'], c)
    return ('draw', page, c, tuple(round(v) for v in o['bbox']))


def merge_draws(rows):
    """Fill and stroke of one drawing as one mark: drawings of a class whose
    boxes differ by at most 0.6 points on every side"""
    reps = defaultdict(list)
    out = []
    for r in rows:
        keys = []
        for m, o in ((r['ma'], r['a']), (r['mb'], r['b'])):
            if m[0] == 'draw':
                lst = reps[(m[1], m[2])]
                for rep in lst:
                    if all(abs(u - v) <= 0.6 for u, v in zip(rep[1], o['bbox'])):
                        m = rep[0]
                        break
                else:
                    lst.append((m, o['bbox']))
            keys.append(m)
        r['key'] = tuple(sorted(keys, key=str))
        out.append(r)
    return out


def outline_index(path):
    """Boxes of the marks other than lines, by PDF, page, and rounded corner,
    to find the outline that LilyPond strokes around a filled shape"""
    idx = defaultdict(list)
    for line in open(path):
        if not line.startswith('{'):
            continue
        c = json.loads(line)
        for o in (c['a'], c['b']):
            if o['k'] != 'LINE':
                x0, y0 = o['bbox'][:2]
                idx[(c['pdf'], c['page'], round(x0), round(y0))].append((o['bbox'], o))
    return idx


def outline_of(idx, pdf, page, o):
    """Mark whose outline line o is: a box at most 0.6 points larger"""
    x0, y0 = o['bbox'][:2]
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for bb, m in idx.get((pdf, page, round(x0) + dx, round(y0) + dy), ()):
                if all(0 <= u - v <= 0.6 for u, v in zip(bb[:2], o['bbox'][:2])) and \
                        all(0 <= v - u <= 0.6 for u, v in zip(bb[2:], o['bbox'][2:])):
                    return m
    return None


HEADS = defaultdict(list)
PDF, PAGE = [None], [None]


def load(path):
    idx = outline_index(path)
    for line in open(path):
        if line.startswith('{'):
            c = json.loads(line)
            ks = {c['a']['k'], c['b']['k']}
            if ks == {'HEAD', 'CURVE'}:
                h, cv = (c['a'], c['b']) if c['a']['k'] == 'HEAD' else (c['b'], c['a'])
                HEADS[(c['pdf'], c['page'], tuple(cv['bbox']))].append(h['bbox'])
    rows = []
    for line in open(path):
        if not line.startswith('{'):
            print(line.rstrip()[:300], file=sys.stderr)
            continue
        c = json.loads(line)
        a, b = c['a'], c['b']
        if a['k'] == 'LINE':
            a = outline_of(idx, c['pdf'], c['page'], a) or a
        if b['k'] == 'LINE':
            b = outline_of(idx, c['pdf'], c['page'], b) or b
        if a is b:
            continue
        ca, cb = cls(a), cls(b)
        PDF[0], PAGE[0] = c['pdf'], c['page']
        if normal(a, b, ca, cb, c['at']):
            continue
        if cb < ca:
            a, b, ca, cb = b, a, cb, ca
        p = c['page']
        rows.append({'pdf': c['pdf'], 'page': p, 'a': a, 'b': b, 'ca': ca, 'cb': cb,
                     'ma': mark(a, ca, p), 'mb': mark(b, cb, p), 'area': c['area'], 'at': c['at']})
    by_pdf = defaultdict(list)
    for r in rows:
        by_pdf[r['pdf']].append(r)
    out = {}
    for pdf, rs in by_pdf.items():
        seen = {}
        for r in merge_draws(rs):
            if r['key'] not in seen:
                seen[r['key']] = r
        out[pdf] = list(seen.values())
    return out


def main():
    path, mode = sys.argv[1], sys.argv[2]
    res = load(path)
    for pdf in sorted(res):
        rs = res[pdf]
        if mode == 'json':
            for r in rs:
                print(json.dumps({k: r[k] for k in ('pdf', 'page', 'ca', 'cb', 'a', 'b', 'area', 'at')}))
            continue
        kinds = defaultdict(list)
        for r in rs:
            kinds[f"{r['ca']}/{r['cb']}"].append(r['page'])
        summary = '; '.join(f"{k} {len(v)} (p. {','.join(str(p) for p in sorted(set(v)))})"
                            for k, v in sorted(kinds.items(), key=lambda kv: -len(kv[1])))
        print(f'== {pdf}: {len(rs)}: {summary}')
        if mode == 'list':
            for r in sorted(rs, key=lambda r: (r['page'], r['a']['bbox'][1])):
                a, b = r['a'], r['b']
                print(f"   p{r['page']} {r['ca']}[{a['text'] or a['n']}] {a['bbox']} / {r['cb']}[{b['text'] or b['n']}] {b['bbox']} area {r['area']}")


if __name__ == '__main__':
    main()
