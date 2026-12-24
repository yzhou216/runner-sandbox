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


class SafeNames(list):
    """Glyph names by glyph index, with a made-up name past the end"""

    def __getitem__(self, gid):
        return list.__getitem__(self, gid) if 0 <= gid < len(self) else f'g{gid}'


class Fonts:
    def __init__(self, doc):
        self.doc, self.fonts, self.cache = doc, {}, {}

    def load(self, page, name):
        if name in self.fonts:
            return self.fonts[name]
        for xref, ext, typ, base, *_ in page.get_fonts(full=True):
            if base.split('+', 1)[-1] == name:
                buf = self.doc.extract_font(xref)[3]
                try:
                    cff = CFFFontSet()
                    cff.decompile(io.BytesIO(buf), None)
                    top = cff[cff.fontNames[0]]
                    self.fonts[name] = (top.CharStrings, SafeNames(top.charset), top.FontMatrix)
                except Exception:
                    # OpenType or TrueType font; failing that, the glyph
                    # boxes of the text trace stand for the outlines
                    try:
                        from fontTools.ttLib import TTFont
                        tt = TTFont(io.BytesIO(buf))
                        upm = tt['head'].unitsPerEm
                        self.fonts[name] = (tt.getGlyphSet(), SafeNames(tt.getGlyphOrder()),
                                            [1 / upm, 0, 0, 1 / upm, 0, 0])
                    except Exception:
                        self.fonts[name] = (None, SafeNames(), None)
                return self.fonts[name]
        raise KeyError(name)

    def _load_xref(self, xref):
        buf = self.doc.extract_font(xref)[3]
        try:
            cff = CFFFontSet()
            cff.decompile(io.BytesIO(buf), None)
            top = cff[cff.fontNames[0]]
            return (top.CharStrings, SafeNames(top.charset), top.FontMatrix, xref)
        except Exception:
            try:
                from fontTools.ttLib import TTFont
                tt = TTFont(io.BytesIO(buf))
                upm = tt['head'].unitsPerEm
                return (tt.getGlyphSet(), SafeNames(tt.getGlyphOrder()),
                        [1 / upm, 0, 0, 1 / upm, 0, 0], xref)
            except Exception:
                return (None, SafeNames(), None, xref)

    def pick(self, page, name, chars):
        """Font of a span: of the subsets of font NAME on the page, the one
        whose glyph names match the characters of the span"""
        from fontTools.agl import UV2AGL
        base = name.split('+', 1)[-1]
        xrefs = [f[0] for f in page.get_fonts(full=True) if f[3].split('+', 1)[-1] == base]
        cands = []
        for xref in xrefs:
            key = ('xref', xref)
            if key not in self.fonts:
                self.fonts[key] = self._load_xref(xref)
            cands.append(self.fonts[key])
        if not cands:
            return (*self.load(page, name), None)
        if len(cands) == 1:
            return cands[0]

        def score(f):
            return sum(f[1][c[1]] == UV2AGL.get(c[0], f'uni{c[0]:04X}') for c in chars)
        return max(cands, key=score)

    def outline_in(self, font, gid):
        """Contours of glyph GID of a font that pick returned"""
        glyphs, charset, fm, xref = font
        key = ('x', xref, gid)
        if key not in self.cache:
            if glyphs is None or gid >= len(charset):
                self.cache[key] = None
                return None
            pen = FlatPen(glyphs)
            glyphs[charset[gid]].draw(pen)
            self.cache[key] = [[(fm[0] * x + fm[2] * y + fm[4], fm[1] * x + fm[3] * y + fm[5]) for x, y in c]
                               for c in pen.contours]
        return self.cache[key]

    def outline(self, page, name, gid):
        """Return the contours of glyph GID, or None if the font has no
        outlines that fontTools reads."""
        key = (name, gid)
        if key not in self.cache:
            glyphs, charset, fm = self.load(page, name)
            if glyphs is None or gid >= len(charset):
                self.cache[key] = None
                return None
            pen = FlatPen(glyphs)
            glyphs[charset[gid]].draw(pen)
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
