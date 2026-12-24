# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Ink contacts in LilyPond PDFs, with sideways pages turned upright and
the colour of each object recorded.

Each glyph is measured by its outline in the embedded CFF font and each
drawing by its filled area or its stroke widened by half the line width.
Two objects are in contact when their inks touch or overlap (distance 0).
Contacts that engraving makes by construction, such as a note head on its
stem or a staff line through a note head, are left out; see normal().
Slurs and ties are objects of their own, so a curve touching another
curve is reported.

Usage:
  scan.py contacts OUT.jsonl PDF...   every reported contact of each page
  scan.py marks OUT.jsonl PDF...      each text, dynamic, digit, script,
                                      line and curve with its three nearest
                                      objects within 12 points
  scan.py staves OUT.txt PDF...       staves, systems, gaps, overhangs
  scan.py diff PDF_A PDF_B            objects that differ between two PDFs
"""
import json
import math
import os
import re
import sys
from collections import Counter
from multiprocessing import Pool

import pymupdf
from shapely.affinity import affine_transform
from shapely.geometry import box
from shapely.ops import unary_union
from shapely.strtree import STRtree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ink_base import Fonts, glyph_geom, path_geom  # noqa: E402

DIGITS = {'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine'}
DYNS = {'p', 'f', 'm', 'r', 's', 'z', 'n'}


def colour(c):
    """Colour as rrggbb, or None"""
    if c is None:
        return None
    if isinstance(c, (int, float)):
        c = (c, c, c)
    if len(c) == 1:
        c = (c[0],) * 3
    if len(c) != 3:
        return None
    return ''.join(f'{round(v * 255):02x}' for v in c)


def glyph_kind(font, name):
    if not font.startswith('Emmentaler'):
        return 'TEXT'
    base = name.split('.')[0]
    if 'Brace' in font or name.startswith('brace'):
        return 'BRACE'
    table = {'noteheads': 'HEAD', 'rests': 'REST', 'accidentals': 'ACC', 'clefs': 'CLEF',
             'timesig': 'TIMESIG', 'flags': 'FLAG', 'dots': 'DOT', 'pedal': 'PEDAL',
             'brackettips': 'BRACE', 'ties': 'LYRTIE', 'arrowheads': 'ARROW'}
    if name.startswith('scripts.arpeggio'):
        return 'ARP'
    if base == 'scripts':
        return 'SCRIPT'
    if base in table:
        return table[base]
    if base in DIGITS:
        return 'DIGIT'
    if name in DYNS:
        return 'DYN'
    return 'MGLYPH'


def path_kind(p, g):
    items = p['items']
    sig = ''.join(i[0] for i in items)
    x0, y0, x1, y1 = g.bounds
    W, H = x1 - x0, y1 - y0
    dashed = bool(re.match(r'\[\s*[\d.]', p.get('dashes') or ''))
    if 'c' in sig:
        return 'CURVE'
    if 's' in p['type'] and 'f' not in p['type'] and set(sig) == {'l'}:
        if dashed:
            return 'DASH'
        if sig == 'l':
            a, b = items[0][1], items[0][2]
            if abs(a.y - b.y) < 0.01 and abs(a.x - b.x) > 50:
                return 'STAFF'
        return 'LINE'
    # Boxes and polygons, filled or stroked with round joins
    if H > W:
        if W < 0.85:
            return 'STEM'
        return 'BAR' if H >= 8 else 'VBOX'
    # Wider than high: ledger lines and hyphens are thin, beams thick, and
    # a slanted beam is a parallelogram whose vertical extent exceeds its
    # thickness
    pts = []
    for it in items:
        if it[0] == 'l':
            pts += [it[1], it[2]]
        elif it[0] == 're':
            r = it[1]
            pts += [pymupdf.Point(r.x0, r.y0), pymupdf.Point(r.x1, r.y1)]
        elif it[0] == 'qu':
            q = it[1]
            pts += [q.ul, q.ur, q.ll, q.lr]
    xs = sorted(set(round(pt.x, 2) for pt in pts))
    # Thickness at the left edge
    left = [pt.y for pt in pts if abs(pt.x - x0) < 0.6]
    thick = (max(left) - min(left)) if left else H
    if thick < 1.3:
        if 3.5 < W < 14 and H < 1.3:
            return 'LEDGER'
        return 'HBOX'
    return 'BEAM'


class Page:
    def __init__(self, doc, fonts, n):
        page = doc[n - 1]
        self.page = page
        self.rect = page.rect
        objs = []
        trace = [s for s in page.get_texttrace() if s['type'] != 3]
        # Direction of most glyphs: (1, 0) for upright music, (0, -1) or
        # (0, 1) for music printed sideways on a portrait page
        dirs = Counter((round(s['dir'][0]), round(s['dir'][1])) for s in trace for _ in s['chars'])
        dx, dy = dirs.most_common(1)[0][0] if dirs else (1, 0)
        W0, H0 = page.rect.width, page.rect.height
        corners = [(0, 0), (W0, 0), (0, H0), (W0, H0)]
        us = [dx * x + dy * y for x, y in corners]
        vs = [-dy * x + dx * y for x, y in corners]
        self.T = [dx, dy, -dy, dx, -min(us), -min(vs)]
        self.sideways = (dx, dy) != (1, 0)
        if self.sideways:
            self.rect = pymupdf.Rect(0, 0, max(us) - min(us), max(vs) - min(vs))
        T = self.T
        tf = (lambda g: affine_transform(g, T)) if self.sideways else (lambda g: g)
        tp = lambda pt: pymupdf.Point(T[0] * pt.x + T[1] * pt.y + T[4], T[2] * pt.x + T[3] * pt.y + T[5])

        def tpath(p):
            if not self.sideways:
                return p
            items = []
            for it in p['items']:
                if it[0] in ('l', 'c'):
                    items.append((it[0], *[tp(v) for v in it[1:]]))
                elif it[0] == 're':
                    a, b = tp(pymupdf.Point(it[1].x0, it[1].y0)), tp(pymupdf.Point(it[1].x1, it[1].y1))
                    items.append(('re', pymupdf.Rect(min(a.x, b.x), min(a.y, b.y), max(a.x, b.x), max(a.y, b.y)), *it[2:]))
                elif it[0] == 'qu':
                    q = it[1]
                    items.append(('qu', pymupdf.Quad(tp(q.ul), tp(q.ur), tp(q.ll), tp(q.lr))))
                else:
                    items.append(it)
            return {**p, 'items': items}
        for si, s in enumerate(page.get_texttrace()):
            if s['type'] == 3:
                continue
            font = s['font'].split('+', 1)[-1]
            fnt = fonts.pick(page, s['font'], s['chars'])
            names = fnt[1]
            text = ''.join(chr(c[0]) if 32 <= c[0] < 0xfffd and not font.startswith('Emmentaler')
                           else '{' + names[c[1]] + '}' for c in s['chars'])
            for c in s['chars']:
                cs = fonts.outline_in(fnt, c[1]) if fnt[3] is not None else fonts.outline(page, s['font'], c[1])
                g = box(*c[3]) if cs is None else glyph_geom(cs, c[2], s['size'], s['dir'])
                if g.is_empty:
                    continue
                g = tf(g)
                name = names[c[1]]
                objs.append({'k': glyph_kind(font, name), 'n': name, 'span': si, 'text': text,
                             'font': font, 'size': round(s['size'], 2), 'g': g,
                             'col': colour(s.get('color'))})
        for p in page.get_drawings():
            g = path_geom(p)
            if g is None or g.is_empty:
                continue
            g = tf(g)
            q = tpath(p)
            objs.append({'k': path_kind(q, g), 'n': ''.join(i[0] for i in p['items'])[:16],
                         'span': None, 'text': '', 'font': '', 'size': p.get('width') or 0, 'g': g,
                         'col': colour(p.get('fill') if 'f' in p['type'] else p.get('color'))})
        self.objs = objs
        for i, o in enumerate(objs):
            o['i'] = i
        self.tree = STRtree([o['g'] for o in objs])
        self.staves = self.find_staves()
        sp = sorted(st['space'] for st in self.staves)
        self.space = sp[len(sp) // 2] if sp else 5.0
        self.systems = self.find_systems()
        for o in objs:
            o['staff'] = self.staff_of(o['g'])
            o['sys'] = self.system_of(o['g'])
            o['_pg'] = self

    def find_staves(self):
        lines = sorted((o['g'].bounds[1], o['g'].bounds[0], o['g'].bounds[2], o['i'])
                       for o in self.objs if o['k'] == 'STAFF')
        staves, cur = [], []
        for ln in lines:
            yc = ln[0]
            if cur and (yc - cur[-1][0] > 12 or abs(ln[1] - cur[-1][1]) > 1 or len(cur) == 5):
                staves.append(cur)
                cur = []
            cur.append(ln)
        if cur:
            staves.append(cur)
        out = []
        for s in staves:
            ys = [o['g'].centroid.y for o in (self.objs[ln[3]] for ln in s)]
            out.append({'top': min(ys), 'bot': max(ys), 'x0': s[0][1], 'x1': s[0][2], 'n': len(s),
                        'space': (max(ys) - min(ys)) / max(len(s) - 1, 1), 'lines': [ln[3] for ln in s]})
        for k, st in enumerate(out):
            for li in st['lines']:
                self.objs[li]['own'] = k
        return out

    def find_systems(self):
        """Group staves joined by a bar line at the start of the staff
        lines (the system start delimiter) into systems."""
        n = len(self.staves)
        parent = list(range(n))

        def find(a):
            while parent[a] != a:
                parent[a] = parent[parent[a]]
                a = parent[a]
            return a
        for o in self.objs:
            if o['k'] != 'BAR':
                continue
            x0, y0, x1, y1 = o['g'].bounds
            hit = [k for k, st in enumerate(self.staves)
                   if abs(x0 - st['x0']) < 1.5 and y0 <= st['top'] + 0.5 and y1 >= st['bot'] - 0.5]
            for a, b in zip(hit, hit[1:]):
                parent[find(a)] = find(b)
        groups = {}
        for k in range(n):
            groups.setdefault(find(k), []).append(k)
        systems = sorted(groups.values(), key=lambda ks: self.staves[ks[0]]['top'])
        return [{'staves': ks, 'top': self.staves[ks[0]]['top'], 'bot': self.staves[ks[-1]]['bot'],
                 'x0': self.staves[ks[0]]['x0'], 'x1': self.staves[ks[0]]['x1']} for ks in systems]

    def staff_of(self, g):
        if not self.staves:
            return None
        cy = g.centroid.y
        return min(range(len(self.staves)),
                   key=lambda k: max(self.staves[k]['top'] - cy, cy - self.staves[k]['bot'], 0))

    def system_of(self, g):
        if not self.systems:
            return None
        cy = g.centroid.y
        return min(range(len(self.systems)),
                   key=lambda k: max(self.systems[k]['top'] - cy, cy - self.systems[k]['bot'], 0))

    def inside_staff(self, o, k):
        st = self.staves[k]
        cy = o['g'].centroid.y
        return st['top'] - 0.1 <= cy <= st['bot'] + 0.1


def curve_ends(g):
    """Leftmost and rightmost points of a curve's ink"""
    coords = []
    geoms = getattr(g, 'geoms', [g])
    for gg in geoms:
        coords += list(gg.exterior.coords)
    left = min(coords)
    right = max(coords)
    return left, right


def normal(pg, a, b):
    if a['span'] is not None and a['span'] == b['span']:
        return True
    ka, kb = a['k'], b['k']
    pair = frozenset((ka, kb))
    # The same drawing filled and stroked as two paths
    if ka == kb and a['span'] is None and b['span'] is None and \
            all(abs(u - v) < 0.3 for u, v in zip(a['g'].bounds, b['g'].bounds)):
        return True
    if ka == kb == 'SCRIPT' and a['n'].startswith('scripts.trill_element') and b['n'].startswith('scripts.trill_element'):
        return True
    if 'STAFF' in pair:
        line, o = (a, b) if ka == 'STAFF' else (b, a)
        ko = o['k']
        own = line.get('own')
        if ko in ('BAR', 'BRACE', 'ARP'):
            return True
        if ko == 'STEM':
            return o['sys'] == pg.system_of(line['g'])
        if ko in ('HEAD', 'BEAM', 'FLAG', 'CLEF', 'TIMESIG', 'ACC', 'REST', 'LEDGER'):
            return o['staff'] == own
        if ko == 'CURVE':
            st = pg.staves[own]
            cy = o['g'].centroid.y
            return st['top'] - 2 * pg.space <= cy <= st['bot'] + 2 * pg.space and o['sys'] == pg.system_of(line['g'])
        if ko == 'DIGIT':
            return o['staff'] == own and pg.inside_staff(o, own)
        return False
    if pair <= {'LEDGER', 'HEAD', 'STEM', 'REST'} and 'LEDGER' in pair:
        return True
    if pair in ({'HEAD', 'STEM'}, {'HEAD'}, {'HEAD', 'FLAG'}, {'STEM', 'BEAM'}, {'STEM', 'FLAG'},
                {'BEAM'}, {'FLAG'}, {'BAR'}, {'BAR', 'BRACE'}, {'BRACE'}, {'ARP'}, {'LINE'},
                {'DASH'}, {'PEDAL'}, {'LEDGER'}):
        return True
    if pair == {'CURVE', 'STEM'}:
        c, s = (a, b) if ka == 'CURVE' else (b, a)
        (lx, ly), (rx, ry) = curve_ends(c['g'])
        sx0, sy0, sx1, sy1 = s['g'].bounds
        near = lambda x: sx0 - 1.5 <= x <= sx1 + 1.5
        return near(lx) or near(rx)
    if pair == {'CURVE', 'BAR'}:
        return True
    return False


def describe(o):
    t = o['text'] if o['k'] in ('TEXT',) else ''
    return {'k': o['k'], 'n': o['n'], 'text': t[:60], 'bbox': [round(v, 2) for v in o['g'].bounds],
            'staff': o['staff'], 'sys': o['sys'], 'col': o.get('col'), 'font': o['font'], 'span': o['span'],
            'inside': o['staff'] is not None and o['g'].centroid.y >= o['_pg'].staves[o['staff']]['top'] - 0.1
            and o['g'].centroid.y <= o['_pg'].staves[o['staff']]['bot'] + 0.1}


DOCS = {}


def get_page(path, n):
    if path not in DOCS:
        d = pymupdf.open(path)
        DOCS[path] = (d, Fonts(d))
    return Page(*DOCS[path], n)


def page_count(path):
    return len(pymupdf.open(path))


def contacts_of(args):
    path, n = args
    pg = get_page(path, n)
    out = []
    geoms = [o['g'] for o in pg.objs]
    left, right = pg.tree.query(geoms, predicate='intersects')
    seen = set()
    for i, j in zip(left, right):
        if i >= j:
            continue
        a, b = pg.objs[i], pg.objs[j]
        if normal(pg, a, b):
            continue
        key = (i, j)
        if key in seen:
            continue
        seen.add(key)
        inter = a['g'].intersection(b['g'])
        out.append({'pdf': path, 'page': n, 'a': describe(a), 'b': describe(b),
                    'area': round(inter.area, 4), 'at': [round(v, 2) for v in (inter.bounds if not inter.is_empty else a['g'].bounds)]})
    return out


def marks_of(args):
    path, n = args
    pg = get_page(path, n)
    out = []
    # Marks: text spans, dynamic spans, and each digit, script, pedal glyph,
    # line, dash, curve, hbox
    groups = {}
    for o in pg.objs:
        if o['k'] in ('TEXT', 'DYN', 'PEDAL', 'ARP') and o['span'] is not None:
            groups.setdefault(('span', o['span']), []).append(o['i'])
        elif o['k'] in ('DIGIT', 'SCRIPT', 'LINE', 'DASH', 'CURVE', 'HBOX', 'DOT', 'MGLYPH', 'ACC'):
            groups.setdefault(('obj', o['i']), []).append(o['i'])
    for key, idx in groups.items():
        g = unary_union([pg.objs[i]['g'] for i in idx])
        sidx = set(idx)
        near = []
        for j in pg.tree.query(g.buffer(12)):
            if j in sidx:
                continue
            o = pg.objs[j]
            if key[0] == 'span' and o['span'] is not None and o['span'] == key[1]:
                continue
            d = g.distance(o['g'])
            if d < 12:
                near.append((d, j))
        near.sort()
        # nearest per kind
        best = {}
        for d, j in near:
            k = pg.objs[j]['k']
            if k not in best:
                best[k] = (d, j)
        first = pg.objs[idx[0]]
        out.append({'pdf': path, 'page': n, 'k': first['k'],
                    'text': first['text'][:60] if first['k'] in ('TEXT', 'DYN', 'PEDAL') else first['n'],
                    'bbox': [round(v, 2) for v in g.bounds], 'staff': first['staff'], 'sys': first['sys'],
                    'near': [{'d': round(d, 3), **describe(pg.objs[j])} for d, j in near[:4]],
                    'bykind': {k: [round(d, 3), [round(v, 1) for v in pg.objs[j]['g'].bounds]] for k, (d, j) in best.items()}})
    return out


def staves_of(args):
    path, n = args
    pg = get_page(path, n)
    lines = [f'{path} page {n}: {len(pg.staves)} staves, {len(pg.systems)} systems, space {pg.space:.3f}']
    for k, sy in enumerate(pg.systems):
        gap = ''
        if k + 1 < len(pg.systems):
            gap = f' gap to next {pg.systems[k + 1]["top"] - sy["bot"]:.2f}'
        inner = []
        for a, b in zip(sy['staves'], sy['staves'][1:]):
            inner.append(f'{pg.staves[b]["top"] - pg.staves[a]["bot"]:.2f}')
        # Ink right of the end of the staff lines and left of their start
        band = box(0, sy['top'] - 3 * pg.space, pg.rect.width, sy['bot'] + 3 * pg.space)
        over = []
        for o in pg.objs:
            if o['sys'] != k or o['k'] in ('STAFF',):
                continue
            x0, y0, x1, y1 = o['g'].bounds
            if x1 > sy['x1'] + 0.3 and y1 > sy['top'] - 6 * pg.space and y0 < sy['bot'] + 6 * pg.space:
                over.append((round(x1 - sy['x1'], 2), o['k'], (o['text'] or o['n'])[:30]))
        over.sort(reverse=True)
        lines.append(f'  system {k + 1}: staves {len(sy["staves"])} y {sy["top"]:.2f}..{sy["bot"]:.2f} x {sy["x0"]:.1f}..{sy["x1"]:.1f}'
                     f' inner {",".join(inner)}{gap}' + (f' RIGHT-OVERHANG {over[:3]}' if over else ''))
    # Ink outside the page
    W, H = pg.rect.width, pg.rect.height
    out = [o for o in pg.objs if o['g'].bounds[0] < 0 or o['g'].bounds[1] < 0 or o['g'].bounds[2] > W or o['g'].bounds[3] > H]
    if out:
        lines.append(f'  OUTSIDE PAGE: {[(o["k"], o["n"]) for o in out[:5]]}')
    return lines


def safe(job):
    fn, pdf, n = job
    try:
        return fn((pdf, n))
    except Exception:
        import traceback
        return [f'ERROR {pdf} page {n}: ' + traceback.format_exc().replace(chr(10), ' | ')]


def run_pages(fn, pdfs):
    jobs = []
    for p in pdfs:
        try:
            jobs += [(fn, p, n) for n in range(1, page_count(p) + 1)]
        except Exception as e:
            print(f'ERROR {p}: {e!r}', file=sys.stderr)
    with Pool(os.cpu_count() or 2) as pool:
        for res in pool.imap(safe, jobs, chunksize=1):
            yield res


def obj_signature(o):
    x0, y0, x1, y1 = o['g'].bounds
    return (o['k'], o['n'], o['text'][:40] if o['k'] == 'TEXT' else '', round(x0, 1), round(y0, 1), round(x1, 1), round(y1, 1))


def cmd_diff(a, b):
    na, nb = page_count(a), page_count(b)
    print(f'diff {a} ({na} pages) {b} ({nb} pages)')
    for n in range(1, min(na, nb) + 1):
        A = Counter(obj_signature(o) for o in get_page(a, n).objs)
        B = Counter(obj_signature(o) for o in get_page(b, n).objs)
        only_a = A - B
        only_b = B - A
        if only_a or only_b:
            print(f' page {n}: {sum(only_a.values())} only in A, {sum(only_b.values())} only in B')
            for s in sorted(only_a)[:40]:
                print('   A', s)
            for s in sorted(only_b)[:40]:
                print('   B', s)


def main():
    cmd = sys.argv[1]
    if cmd == 'diff':
        cmd_diff(sys.argv[2], sys.argv[3])
        return
    out, pdfs = sys.argv[2], sys.argv[3:]
    fn = {'contacts': contacts_of, 'marks': marks_of, 'staves': staves_of}[cmd]
    with open(out, 'w') as f:
        for res in run_pages(fn, pdfs):
            for r in res:
                f.write((json.dumps(r) if not isinstance(r, str) else r) + '\n')


if __name__ == '__main__':
    main()
