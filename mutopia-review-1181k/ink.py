# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Minimum distances between the ink of marks in a LilyPond PDF.

Glyphs are measured by their outlines in the embedded CFF fonts, and
drawings by their filled areas or by their strokes widened by half the
line width.  Distances are in points; 0 means the inks touch.

Commands, one per line of a command file or as arguments:
  staves PDF                      staff lines and gaps of each page
  word PDF PAGE REGEX [X0 Y0 X1 Y1]
                                  spans whose text matches REGEX, with the
                                  distance to the nearest other ink
  box PDF PAGE X0 Y0 X1 Y1 [FONTREGEX]
                                  glyphs whose centre lies in the box, as one
                                  mark, with the distance to other ink
  spans PDF PAGE [X0 Y0 X1 Y1]    list the spans of a page
"""
import io
import math
import re
import sys

import pymupdf
from fontTools.cffLib import CFFFontSet
from fontTools.pens.basePen import BasePen
from shapely.geometry import LineString, Polygon, box
from shapely.ops import substring, unary_union
from shapely.strtree import STRtree

STEPS = 12


def steps(p0, p1, p2, p3, chord):
    """Return the number of chords for a cubic: at least STEPS, and enough
    that no chord is longer than CHORD, measured on the control polygon,
    so that a chord strays at most about CHORD squared over eight times the
    radius of curvature from the curve."""
    length = math.dist(p0, p1) + math.dist(p1, p2) + math.dist(p2, p3)
    return max(STEPS, math.ceil(length / chord))


def cubic(p0, p1, p2, p3, t):
    u = 1 - t
    return (u**3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t**3 * p3[0],
            u**3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t**3 * p3[1])


class FlatPen(BasePen):
    def __init__(self, glyphset=None):
        super().__init__(glyphset)
        self.contours, self.cur = [], []

    def _moveTo(self, p):
        self._flush()
        self.cur = [p]

    def _lineTo(self, p):
        self.cur.append(p)

    def _curveToOne(self, p1, p2, p3):
        p0 = self.cur[-1]
        n = steps(p0, p1, p2, p3, 10)
        self.cur.extend(cubic(p0, p1, p2, p3, i / n) for i in range(1, n + 1))

    def _closePath(self):
        self._flush()

    def _endPath(self):
        self._flush()

    def _flush(self):
        if len(self.cur) >= 3:
            self.contours.append(self.cur)
        self.cur = []


def signed_area(pts):
    return sum(pts[i][0] * pts[(i + 1) % len(pts)][1] - pts[(i + 1) % len(pts)][0] * pts[i][1]
               for i in range(len(pts))) / 2


class Fonts:
    def __init__(self, doc):
        self.doc, self.fonts, self.cache = doc, {}, {}

    def load(self, page, name):
        if name in self.fonts:
            return self.fonts[name]
        for xref, ext, typ, base, *_ in page.get_fonts(full=True):
            if base.split('+', 1)[-1] == name:
                buf = self.doc.extract_font(xref)[3]
                cff = CFFFontSet()
                cff.decompile(io.BytesIO(buf), None)
                top = cff[cff.fontNames[0]]
                self.fonts[name] = (top, list(top.charset), top.FontMatrix)
                return self.fonts[name]
        raise KeyError(name)

    def outline(self, page, name, gid):
        key = (name, gid)
        if key not in self.cache:
            top, charset, fm = self.load(page, name)
            pen = FlatPen()
            top.CharStrings[charset[gid]].draw(pen)
            cs = [[(fm[0] * x + fm[2] * y + fm[4], fm[1] * x + fm[3] * y + fm[5]) for x, y in c]
                  for c in pen.contours]
            self.cache[key] = cs
        return self.cache[key]


def glyph_geom(contours, origin, size, d):
    ux, uy = d
    vx, vy = uy, -ux
    polys = []
    for c in contours:
        pts = [(origin[0] + size * (x * ux + y * vx), origin[1] + size * (x * uy + y * vy)) for x, y in c]
        polys.append((signed_area(c), Polygon(pts).buffer(0)))
    outer = unary_union([p for a, p in polys if a > 0])
    holes = unary_union([p for a, p in polys if a < 0])
    g = outer.difference(holes) if not holes.is_empty else outer
    if g.is_empty:
        g = unary_union([p for _, p in polys])
    return g


def dash_parts(line, dashes):
    m = re.match(r'\[(.*)\]\s*([-\d.]+)', dashes or '')
    if not m or not m.group(1).strip():
        return [line]
    pat = [float(v) for v in m.group(1).split()]
    if len(pat) % 2:
        pat *= 2
    phase = float(m.group(2))
    total, parts, pos, i, on = line.length, [], -phase, 0, True
    while pos < total:
        end = pos + pat[i % len(pat)]
        if on and end > 0:
            parts.append(substring(line, max(pos, 0), min(end, total)))
        pos, i, on = end, i + 1, not on
    return parts or [line]


def path_geom(p):
    subs, cur, closed = [], [], []
    for it in p['items']:
        if it[0] == 're':
            r = it[1]
            subs.append([(r.x0, r.y0), (r.x1, r.y0), (r.x1, r.y1), (r.x0, r.y1)])
            closed.append(True)
            continue
        if it[0] == 'qu':
            q = it[1]
            subs.append([tuple(q.ul), tuple(q.ur), tuple(q.lr), tuple(q.ll)])
            closed.append(True)
            continue
        a = tuple(it[1])
        if not cur or math.dist(cur[-1], a) > 1e-3:
            if len(cur) >= 2:
                subs.append(cur)
                closed.append(p.get('closePath', False))
            cur = [a]
        if it[0] == 'l':
            cur.append(tuple(it[2]))
        elif it[0] == 'c':
            pts = [tuple(v) for v in it[1:5]]
            n = steps(*pts, 0.2)
            cur.extend(cubic(*pts, i / n) for i in range(1, n + 1))
    if len(cur) >= 2:
        subs.append(cur)
        closed.append(p.get('closePath', False) or math.dist(cur[0], cur[-1]) < 1e-3)
    geoms = []
    if 'f' in p['type']:
        for s in subs:
            if len(s) >= 3:
                geoms.append(Polygon(s).buffer(0))
    if 's' in p['type']:
        w = (p.get('width') or 0) / 2
        cap = {0: 'flat', 1: 'round', 2: 'square'}.get((p.get('lineCap') or (0,))[0], 'flat')
        join = {0: 'mitre', 1: 'round', 2: 'bevel'}.get(int(p.get('lineJoin') or 0), 'mitre')
        for s, c in zip(subs, closed):
            line = LineString(s + [s[0]] if c and len(s) > 2 else s)
            for part in dash_parts(line, p.get('dashes')):
                geoms.append(part.buffer(max(w, 1e-3), cap_style=cap, join_style=join))
    return unary_union(geoms) if geoms else None


class Page:
    def __init__(self, doc, fonts, n):
        self.page = doc[n - 1]
        self.objs = []  # (label, geom, span id)
        for si, s in enumerate(self.page.get_texttrace()):
            if s['type'] == 3:
                continue
            names = fonts.load(self.page, s['font'])[1]
            chars = [chr(c[0]) if 32 <= c[0] < 0xfffd and not s['font'].startswith('Emmentaler')
                     else '{' + names[c[1]] + '}' for c in s['chars']]
            text = ''.join(chars)
            for c, ch in zip(s['chars'], chars):
                g = glyph_geom(fonts.outline(self.page, s['font'], c[1]), c[2], s['size'], s['dir'])
                if not g.is_empty:
                    self.objs.append((f"glyph {s['font']} {ch} in {text!r}", g, si, text))
        for p in self.page.get_drawings():
            g = path_geom(p)
            if g is not None and not g.is_empty:
                sig = ''.join(i[0] for i in p['items'])[:12]
                self.objs.append((f"path {p['type']} {sig} w={p.get('width') or 0:.2f}", g, None, None))
        self.tree = STRtree([o[1] for o in self.objs])

    def nearest(self, target_idx, k=5, radius=20):
        tg = unary_union([self.objs[i][1] for i in target_idx])
        cand = self.tree.query(tg.buffer(radius))
        res = sorted((tg.distance(self.objs[j][1]), j) for j in cand if j not in set(target_idx))
        return tg, res[:k]


def fmt_bounds(g):
    return '(' + ', '.join(f'{v:.1f}' for v in g.bounds) + ')'


def report(pg, idx, title):
    tg, res = pg.nearest(idx)
    print(f'  {title} at {fmt_bounds(tg)}: nearest {res[0][0]:.2f}' if res else f'  {title}: nothing near')
    for d, j in res:
        print(f'    {d:6.2f} {pg.objs[j][0]} {fmt_bounds(pg.objs[j][1])}')


PAGES = {}
DOCS = {}


def get_page(path, n):
    if path not in DOCS:
        d = pymupdf.open(path)
        DOCS[path] = (d, Fonts(d))
    if (path, n) not in PAGES:
        PAGES[(path, n)] = Page(*DOCS[path], n)
    return PAGES[(path, n)]


def inbox(g, bx):
    return bx is None or bx.contains(g.centroid)


def pages_of(path, n):
    if n == '*':
        return range(1, len(pymupdf.open(path)) + 1)
    return [int(n)]


def cmd_word(path, n, regex, *b):
    bx = box(*map(float, b)) if b else None
    print(f'word {path.split("/")[-1]} p{n} /{regex}/ {b if b else ""}')
    for k in pages_of(path, n):
        pg = get_page(path, k)
        spans = {}
        for i, o in enumerate(pg.objs):
            if o[2] is not None and re.search(regex, o[3]):
                spans.setdefault(o[2], []).append(i)
        for si, idx in spans.items():
            if inbox(unary_union([pg.objs[i][1] for i in idx]), bx):
                report(pg, idx, f'p{k} {pg.objs[idx[0]][3]!r} {pg.objs[idx[0]][0].split()[1]}')


def cmd_glyphs(path, n, regex, glyphre, *b):
    """Each glyph matching GLYPHRE in spans matching REGEX, excluding only itself"""
    bx = box(*map(float, b)) if b else None
    print(f'glyphs {path.split("/")[-1]} p{n} /{regex}/ /{glyphre}/ {b if b else ""}')
    for k in pages_of(path, n):
        pg = get_page(path, k)
        for i, o in enumerate(pg.objs):
            if o[2] is not None and re.search(regex, o[3]) and re.search(glyphre, o[0]) and inbox(o[1], bx):
                report(pg, [i], f'p{k} {o[0]}')


def kind_spans(pg, regex):
    """Marks of a kind: each digit glyph alone, or a run of adjacent dynamic letters"""
    marks, key, last = {}, 0, None
    for i, o in enumerate(pg.objs):
        name = o[0].split()[2] if o[0].startswith('glyph Emmentaler') else ''
        if o[2] is not None and re.fullmatch(regex, name):
            if regex == DYN and last is not None and pg.objs[last][2] == o[2] \
                    and abs(o[1].bounds[0] - pg.objs[last][1].bounds[2]) < 1.5 \
                    and abs(o[1].bounds[3] - pg.objs[last][1].bounds[3]) < 3:
                marks[key].append(i)
            else:
                key += 1
                marks[key] = [i]
            last = i
        else:
            last = None
    return marks


def mark_text(pg, idx):
    return ''.join(pg.objs[i][0].split()[2] for i in idx)


DIGITS = r'\{(fattened\.)?(zero|one|two|three|four|five|six|seven|eight|nine)(\.alt)?\}'
DYN = r'\{[pfmsrz]\}'


def cmd_kind(path, n, kind, *b):
    """Every fingering (digits) or dynamic (dyn) span with its nearest ink"""
    bx = box(*map(float, b)) if b else None
    regex = DIGITS if kind == 'digits' else DYN
    print(f'{kind} {path.split("/")[-1]} p{n} {b if b else ""}')
    for k in pages_of(path, n):
        pg = get_page(path, k)
        for si, idx in kind_spans(pg, regex).items():
            g = unary_union([pg.objs[i][1] for i in idx])
            if inbox(g, bx):
                tg, res = pg.nearest(idx, k=2)
                near = '; '.join(f'{d:.2f} {pg.objs[j][0]} {fmt_bounds(pg.objs[j][1])}' for d, j in res)
                print(f'  p{k} {mark_text(pg, idx)} {fmt_bounds(g)} nearest {near}')


def cmd_kinddiff(path_a, path_b, kind):
    """Spans of a kind that move between two PDFs, matched by page, text, and x"""
    regex = DIGITS if kind == 'digits' else DYN
    print(f'{kind}diff {path_a.split("/")[-1]} -> {path_b}')
    na, nb = len(pymupdf.open(path_a)), len(pymupdf.open(path_b))
    for k in range(1, min(na, nb) + 1):
        A, B = get_page(path_a, k), get_page(path_b, k)
        sa = [(mark_text(A, idx), unary_union([A.objs[i][1] for i in idx]), idx) for idx in kind_spans(A, regex).values()]
        sb = [(mark_text(B, idx), unary_union([B.objs[i][1] for i in idx]), idx) for idx in kind_spans(B, regex).values()]
        used = set()
        for t, g, idx in sa:
            cands = [(abs(g.bounds[0] - h.bounds[0]) + abs(g.bounds[1] - h.bounds[1]) / 50, j) for j, (u, h, _) in enumerate(sb)
                     if u == t and j not in used and abs(g.bounds[0] - h.bounds[0]) < 3]
            if not cands:
                print(f'  p{k} {t} {fmt_bounds(g)} unmatched')
                continue
            _, j = min(cands)
            used.add(j)
            h = sb[j][1]
            dy = h.bounds[1] - g.bounds[1]
            dx = h.bounds[0] - g.bounds[0]
            if abs(dy) > 0.05 or abs(dx) > 0.05:
                _, ra = A.nearest(idx, k=1)
                _, rb = B.nearest(sb[j][2], k=1)
                print(f'  p{k} {t} at {fmt_bounds(g)} moves dx {dx:.2f} dy {dy:.2f}; nearest before {ra[0][0]:.2f} {A.objs[ra[0][1]][0]}; after {rb[0][0]:.2f} {B.objs[rb[0][1]][0]} {fmt_bounds(B.objs[rb[0][1]][1])}')


def cmd_box(path, n, x0, y0, x1, y1, fontre='.'):
    pg = get_page(path, int(n))
    bx = box(float(x0), float(y0), float(x1), float(y1))
    idx = [i for i, o in enumerate(pg.objs) if o[2] is not None and re.search(fontre, o[0]) and bx.contains(o[1].centroid)]
    print(f'box {path.split("/")[-1]} p{n} {x0} {y0} {x1} {y1} /{fontre}/: {len(idx)} glyphs {" ".join(sorted(set(pg.objs[i][3] for i in idx)))!r}')
    if idx:
        report(pg, idx, 'mark')


def cmd_spans(path, n, *b):
    pg = get_page(path, int(n))
    bx = box(*map(float, b)) if b else None
    seen = set()
    print(f'spans {path.split("/")[-1]} p{n}')
    for o in pg.objs:
        if o[2] is not None and o[2] not in seen and inbox(o[1], bx):
            seen.add(o[2])
            g = unary_union([p[1] for p in pg.objs if p[2] == o[2]])
            print(f'  {o[2]:4d} {o[3]!r} {o[0].split()[1]} {fmt_bounds(g)}')


def cmd_staves(path):
    d = pymupdf.open(path)
    print(f'staves {path.split("/")[-1]}')
    for n, page in enumerate(d, 1):
        lines = []
        for p in page.get_drawings():
            if p['type'] == 's' and len(p['items']) == 1 and p['items'][0][0] == 'l':
                a, b = p['items'][0][1], p['items'][0][2]
                if abs(a.y - b.y) < 0.01 and abs(b.x - a.x) > 60:
                    lines.append((round(a.y, 3), min(a.x, b.x), max(a.x, b.x), p['width']))
        lines.sort()
        staves, cur = [], []
        for ln in lines:
            if cur and (ln[0] - cur[-1][0] > 12 or abs(ln[1] - cur[-1][1]) > 1 or len(cur) == 5):
                staves.append(cur)
                cur = []
            cur.append(ln)
        if cur:
            staves.append(cur)
        print(f' page {n}: {len(staves)} staves')
        for i, s in enumerate(staves):
            w = s[0][3]
            gap = ''
            if i + 1 < len(staves):
                nxt = staves[i + 1]
                cc = nxt[0][0] - s[-1][0]
                gap = f'  next: centre gap {cc:.2f}, ink gap {cc - (w + nxt[0][3]) / 2:.2f}'
            print(f'  staff {i + 1}: lines {len(s)} y {s[0][0]:.2f}..{s[-1][0]:.2f} x {s[0][1]:.1f}..{s[0][2]:.1f} w {w:.3f} space {(s[-1][0] - s[0][0]) / max(len(s) - 1, 1):.3f}{gap}')


def staff_lines(page):
    lines = []
    for p in page.get_drawings():
        if p['type'] == 's' and len(p['items']) == 1 and p['items'][0][0] == 'l':
            a, b = p['items'][0][1], p['items'][0][2]
            if abs(a.y - b.y) < 0.01 and abs(b.x - a.x) > 60:
                lines.append((round(a.y, 3), min(a.x, b.x), max(a.x, b.x), p['width']))
    lines.sort()
    staves, cur = [], []
    for ln in lines:
        if cur and (ln[0] - cur[-1][0] > 12 or abs(ln[1] - cur[-1][1]) > 1 or len(cur) == 5):
            staves.append(cur)
            cur = []
        cur.append(ln)
    if cur:
        staves.append(cur)
    return staves


def kind_of(label, g):
    if label.startswith('glyph'):
        return label.split()[2]
    x0, y0, x1, y1 = g.bounds
    sig = label.split()[2]
    if sig == 'l':
        return 'staffline' if x1 - x0 > 60 else ('barline' if y1 - y0 > x1 - x0 else 'line')
    if sig == 're' and x1 - x0 < 1.2:
        return 'stem'
    if sig in ('re', 'llll', 'qu'):
        return 'beam'
    if 'c' in sig:
        return 'curve'
    return 'path ' + sig


def cmd_syspairs(path, n='*', per='2', k='8'):
    """Report, for each pair of adjacent systems of each page, the gap
    between the bottom line of the upper system and the top line of the
    lower one and the ink contacts between objects whose centroids lie
    nearer to one system than to the other."""
    per, k = int(per), int(k)
    print(f'syspairs {path.split("/")[-1]} p{n} staves per system {per}')
    for pn in pages_of(path, n):
        pg = get_page(path, pn)
        staves = [s for s in staff_lines(pg.page) if len(s) == 5]
        if not staves:
            continue
        sp = sorted((s[-1][0] - s[0][0]) / 4 for s in staves)[len(staves) // 2]
        staves = [s for s in staves if abs((s[-1][0] - s[0][0]) / 4 - sp) < 0.05 * sp]
        systems = [(staves[i][0][0], staves[i + per - 1][-1][0]) for i in range(0, len(staves) - per + 1, per)]
        owner = {}
        for i, o in enumerate(pg.objs):
            cy = o[1].centroid.y
            owner[i] = min(range(len(systems)), key=lambda j: max(systems[j][0] - cy, cy - systems[j][1], 0))
        print(f' page {pn}: {len(systems)} systems, staff space {sp:.3f}')
        for j in range(len(systems) - 1):
            a = [i for i in owner if owner[i] == j]
            b = [i for i in owner if owner[i] == j + 1]
            tree = STRtree([pg.objs[i][1] for i in b])
            pairs = []
            for i in a:
                ga = pg.objs[i][1]
                for q in tree.query(ga.buffer(0.5)):
                    d = ga.distance(pg.objs[b[q]][1])
                    if d < 0.5:
                        pairs.append((d, i, b[q]))
            pairs.sort()
            gap = systems[j + 1][0] - systems[j][1]
            contact = [p for p in pairs if p[0] == 0]
            kinds = {}
            for d, i, q in contact:
                key = kind_of(pg.objs[i][0], pg.objs[i][1]) + ' / ' + kind_of(pg.objs[q][0], pg.objs[q][1])
                kinds[key] = kinds.get(key, 0) + 1
            print(f'  systems {j + 1} ({systems[j][0]:.2f}..{systems[j][1]:.2f}) and {j + 2} ({systems[j + 1][0]:.2f}..{systems[j + 1][1]:.2f}):'
                  f' gap {gap:.2f}, min {pairs[0][0] if pairs else float("nan"):.2f}, contacts {len(contact)}, under 0.5 {len(pairs)}')
            for key, c in sorted(kinds.items(), key=lambda t: -t[1]):
                print(f'    contact {c:3d} {key}')
            for d, i, q in pairs[:k]:
                print(f'    {d:5.2f} {pg.objs[i][0]} {fmt_bounds(pg.objs[i][1])} | {pg.objs[q][0]} {fmt_bounds(pg.objs[q][1])}')


def cmd_curves(path, n='*', limit='0.25', box_=None):
    """List, for each stroked curve of each page, such as a slur or a
    tie, the objects within LIMIT points of its ink, other than its own
    fill."""
    limit = float(limit)
    print(f'curves {path.split("/")[-1]} p{n} within {limit}')
    for pn in pages_of(path, n):
        pg = get_page(path, pn)
        for i, o in enumerate(pg.objs):
            if o[2] is not None or not o[0].startswith('path s') or 'c' not in o[0].split()[2]:
                continue
            g = o[1]
            near = []
            for j in pg.tree.query(g.buffer(limit)):
                if j == i:
                    continue
                h = pg.objs[j][1]
                if pg.objs[j][0].startswith('path f') and all(abs(a - b) < 0.5 for a, b in zip(g.bounds, h.bounds)):
                    continue
                d = g.distance(h)
                if d < limit:
                    near.append((d, j))
            if near:
                print(f'  p{pn} curve {fmt_bounds(g)}')
                for d, j in sorted(near)[:12]:
                    print(f'    {d:5.2f} {kind_of(pg.objs[j][0], pg.objs[j][1])}: {pg.objs[j][0][:70]} {fmt_bounds(pg.objs[j][1])}')


def run(args):
    cmd = args[0]
    {'word': cmd_word, 'box': cmd_box, 'spans': cmd_spans, 'staves': cmd_staves, 'glyphs': cmd_glyphs,
     'kind': cmd_kind, 'kinddiff': cmd_kinddiff, 'syspairs': cmd_syspairs, 'curves': cmd_curves}[cmd](*args[1:])


if __name__ == '__main__':
    if sys.argv[1] == '-f':
        for line in open(sys.argv[2]):
            line = line.strip()
            if line and not line.startswith('#'):
                try:
                    run(line.split('\t') if '\t' in line else line.split())
                except Exception as e:  # keep going
                    print(f'error in {line!r}: {e!r}')
                sys.stdout.flush()
    else:
        run(sys.argv[1:])
