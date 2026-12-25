# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Measure the ink of LilyPond SVG pages whose grobs carry the attributes
of attrs.ily: ink contacts between grobs, the gaps between staves and
systems, and ink past the edge of the paper.

Usage: svgink.py OUTDIR PAPER:FILEBASE:SVG [...]

Writes OUTDIR/contacts.jsonl, OUTDIR/near.jsonl, OUTDIR/pages.jsonl.
"""

import json
import math
import multiprocessing
import re
import sys
import xml.etree.ElementTree as ET

import shapely
from fontTools.pens.basePen import BasePen
from fontTools.ttLib import TTFont
from shapely import affinity
from shapely.geometry import (LineString, LinearRing, MultiPolygon, Point,
                              Polygon, box)
from shapely.ops import nearest_points, unary_union

EPS = 0.001  # Contact: distance at most this, in staff spaces of the SVG
NEAR = 0.02  # Near miss recorded separately
SVGNS = "{http://www.w3.org/2000/svg}"

# Unordered pairs of classes that touch by design
NORMAL = set()


def normal(a, bs):
    for b in bs:
        NORMAL.add(frozenset((a, b)))


IN_STAFF = ["NoteHead", "Stem", "Beam", "Flag", "Accidental",
            "AccidentalCautionary", "AccidentalSuggestion", "Clef", "CueClef",
            "CueEndClef", "ClefModifier", "KeySignature", "KeyCancellation",
            "TimeSignature", "Rest", "MultiMeasureRest", "BarLine", "SpanBar",
            "SystemStartBar", "SystemStartBracket", "SystemStartBrace",
            "SystemStartSquare", "Slur", "Tie", "PhrasingSlur",
            "LaissezVibrerTie", "RepeatTie", "Arpeggio", "Glissando",
            "StemTremolo", "ParenthesesItem", "TrillPitchHead",
            "TrillPitchAccidental", "TrillPitchParentheses", "Custos",
            "AmbitusNoteHead", "AmbitusLine", "AmbitusAccidental",
            "LedgerLineSpanner", "NoteSpacing", "DotColumn"]
normal("StaffSymbol", IN_STAFF)
normal("NoteHead", ["Stem", "NoteHead", "LedgerLineSpanner", "Glissando"])
normal("Stem", ["Beam", "Flag", "StemTremolo", "LedgerLineSpanner"])
normal("TupletBracket", ["TupletNumber"])
normal("SystemStartBar", ["SystemStartBracket", "SystemStartBrace",
                          "SystemStartSquare", "BarLine", "SpanBar"])
normal("SystemStartBracket", ["SystemStartBrace", "SystemStartSquare",
                              "SpanBar", "BarLine"])
normal("SystemStartBrace", ["SystemStartSquare", "SpanBar", "BarLine"])
normal("BarLine", ["SpanBar"])
normal("ClefModifier", ["Clef", "CueClef"])
normal("TrillPitchHead", ["TrillPitchParentheses", "TrillPitchAccidental"])
normal("TrillPitchAccidental", ["TrillPitchParentheses"])
normal("AmbitusNoteHead", ["AmbitusLine", "AmbitusAccidental"])

# Digits that are normal inside a staff when they touch only inner lines
DIGITS = {"TupletNumber", "Fingering", "StringNumber"}
SLURS = {"Slur", "PhrasingSlur"}


_fonts = {}


class RingPen(BasePen):
    """Contours of a glyph as lists of points in font units."""

    def __init__(self, glyphset):
        super().__init__(glyphset)
        self.rings = []
        self.cur = []

    def _moveTo(self, pt):
        if len(self.cur) > 2:
            self.rings.append(self.cur)
        self.cur = [pt]

    def _lineTo(self, pt):
        self.cur.append(pt)

    def _curveToOne(self, p1, p2, p3):
        self.cur.extend(flat_cubic(self._getCurrentPoint(), p1, p2, p3, 4.0))

    def _closePath(self):
        if len(self.cur) > 2:
            self.rings.append(self.cur)
        self.cur = []

    _endPath = _closePath


def font_of(path, face):
    key = (path, face)
    f = _fonts.get(key)
    if f is None:
        tt = TTFont(path, fontNumber=int(face or 0), lazy=True)
        f = {"tt": tt, "order": tt.getGlyphOrder(), "gs": tt.getGlyphSet(),
             "hmtx": tt["hmtx"], "upem": tt["head"].unitsPerEm, "outline": {}}
        _fonts[key] = f
    return f


def glyph_rings(path, face, gi, gn):
    """Contours of a glyph in font units and its advance width."""
    f = font_of(path, face)
    name = None
    if gi not in ("", None):
        k = int(float(gi))
        if 0 <= k < len(f["order"]):
            name = f["order"][k]
    if name is None and gn:
        name = gn
    if name is None or name not in f["gs"]:
        return None, None
    r = f["outline"].get(name)
    if r is None:
        pen = RingPen(f["gs"])
        f["gs"][name].draw(pen)
        pen._closePath()
        r = pen.rings
        f["outline"][name] = r
    return r, f["hmtx"][name][0]


def parse_transform(text):
    m = (1.0, 0.0, 0.0, 1.0, 0.0, 0.0)
    if not text:
        return m
    for name, args in re.findall(r"(\w+)\s*\(([^)]*)\)", text):
        v = [float(x) for x in re.split(r"[\s,]+", args.strip()) if x]
        if name == "translate":
            t = (1, 0, 0, 1, v[0], v[1] if len(v) > 1 else 0.0)
        elif name == "scale":
            t = (v[0], 0, 0, v[1] if len(v) > 1 else v[0], 0, 0)
        elif name == "matrix":
            t = tuple(v)
        elif name == "rotate":
            a = math.radians(v[0])
            c, s = math.cos(a), math.sin(a)
            if len(v) == 3:
                cx, cy = v[1], v[2]
                t = (c, s, -s, c, cx - c * cx + s * cy, cy - s * cx - c * cy)
            else:
                t = (c, s, -s, c, 0, 0)
        else:
            raise ValueError("transform " + name)
        m = compose(m, t)
    return m


def compose(m, t):
    a, b, c, d, e, f = m
    A, B, C, D, E, F = t
    return (a * A + c * B, b * A + d * B, a * C + c * D, b * C + d * D,
            a * E + c * F + e, b * E + d * F + f)


def apply(m, x, y):
    a, b, c, d, e, f = m
    return (a * x + c * y + e, b * x + d * y + f)


def shp(m):
    """Matrix M in the order of shapely's affine_transform."""
    return (m[0], m[2], m[1], m[3], m[4], m[5])


def scale_of(m):
    return math.sqrt(abs(m[0] * m[3] - m[1] * m[2]))


NUM = re.compile(r"[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?")
TOK = re.compile(r"([MmLlHhVvCcSsQqTtAaZz])|" + NUM.pattern)


def tokens(d):
    for m in TOK.finditer(d):
        if m.group(1):
            yield m.group(1)
        else:
            yield float(m.group(0))


def flat_cubic(p0, p1, p2, p3, step=0.01):
    ln = (math.dist(p0, p1) + math.dist(p1, p2) + math.dist(p2, p3))
    n = max(4, min(256, int(math.ceil(ln / step))))
    pts = []
    for i in range(1, n + 1):
        t = i / n
        u = 1 - t
        pts.append((u * u * u * p0[0] + 3 * u * u * t * p1[0] +
                    3 * u * t * t * p2[0] + t * t * t * p3[0],
                    u * u * u * p0[1] + 3 * u * u * t * p1[1] +
                    3 * u * t * t * p2[1] + t * t * t * p3[1]))
    return pts


def flat_arc(p0, rx, ry, phi, large, sweep, p1, m):
    # Endpoint to center parametrization (SVG 1.1 F.6.5), in local units,
    # transformed afterwards
    x1, y1 = p0
    x2, y2 = p1
    if rx == 0 or ry == 0:
        return [apply(m, x2, y2)]
    rx, ry = abs(rx), abs(ry)
    cp, sp = math.cos(math.radians(phi)), math.sin(math.radians(phi))
    dx, dy = (x1 - x2) / 2, (y1 - y2) / 2
    xp, yp = cp * dx + sp * dy, -sp * dx + cp * dy
    lam = xp * xp / (rx * rx) + yp * yp / (ry * ry)
    if lam > 1:
        rx, ry = rx * math.sqrt(lam), ry * math.sqrt(lam)
    num = rx * rx * ry * ry - rx * rx * yp * yp - ry * ry * xp * xp
    den = rx * rx * yp * yp + ry * ry * xp * xp
    co = math.sqrt(max(0, num / den)) if den else 0
    if large == sweep:
        co = -co
    cxp, cyp = co * rx * yp / ry, -co * ry * xp / rx
    cx = cp * cxp - sp * cyp + (x1 + x2) / 2
    cy = sp * cxp + cp * cyp + (y1 + y2) / 2

    def ang(ux, uy, vx, vy):
        a = math.atan2(ux * vy - uy * vx, ux * vx + uy * vy)
        return a
    t1 = ang(1, 0, (xp - cxp) / rx, (yp - cyp) / ry)
    dt = ang((xp - cxp) / rx, (yp - cyp) / ry, (-xp - cxp) / rx,
             (-yp - cyp) / ry)
    if not sweep and dt > 0:
        dt -= 2 * math.pi
    elif sweep and dt < 0:
        dt += 2 * math.pi
    n = max(8, int(abs(dt) / (2 * math.pi) * 128))
    out = []
    for i in range(1, n + 1):
        t = t1 + dt * i / n
        x = cx + rx * math.cos(t) * cp - ry * math.sin(t) * sp
        y = cy + rx * math.cos(t) * sp + ry * math.sin(t) * cp
        out.append(apply(m, x, y))
    return out


def path_subpaths(d, m):
    """Subpaths of path data D under matrix M, each (points, closed)."""
    subs = []
    cur = []
    closed = False
    x = y = 0.0
    sx = sy = 0.0
    lastc = None
    lastq = None
    cmd = None
    toks = list(tokens(d))
    i = 0

    def nums(k):
        nonlocal i
        v = toks[i:i + k]
        i += k
        return v

    def flush():
        nonlocal cur, closed
        if len(cur) > 1:
            subs.append((cur, closed))
        cur = []
        closed = False

    while i < len(toks):
        t = toks[i]
        if isinstance(t, str):
            cmd = t
            i += 1
            if cmd in "Zz":
                closed = True
                x, y = sx, sy
                flush()
                cur = [apply(m, x, y)]
                lastc = lastq = None
                continue
        elif cmd is None:
            raise ValueError("path data without command")
        rel = cmd.islower()
        c = cmd.upper()
        ox, oy = (x, y) if rel else (0.0, 0.0)
        if c == "M":
            px, py = nums(2)
            flush()
            x, y = ox + px, oy + py
            sx, sy = x, y
            cur = [apply(m, x, y)]
            cmd = "l" if rel else "L"
            lastc = lastq = None
        elif c == "L":
            px, py = nums(2)
            x, y = ox + px, oy + py
            cur.append(apply(m, x, y))
            lastc = lastq = None
        elif c == "H":
            (px,) = nums(1)
            x = ox + px
            cur.append(apply(m, x, y))
            lastc = lastq = None
        elif c == "V":
            (py,) = nums(1)
            y = oy + py
            cur.append(apply(m, x, y))
            lastc = lastq = None
        elif c in "CS":
            if c == "C":
                a1, b1, a2, b2, a3, b3 = nums(6)
                c1 = (ox + a1, oy + b1)
            else:
                a2, b2, a3, b3 = nums(4)
                c1 = (2 * x - lastc[0], 2 * y - lastc[1]) if lastc else (x, y)
            c2 = (ox + a2, oy + b2)
            p3 = (ox + a3, oy + b3)
            if not cur:
                cur = [apply(m, x, y)]
            cur.extend(flat_cubic(apply(m, x, y), apply(m, *c1),
                                  apply(m, *c2), apply(m, *p3)))
            lastc = c2
            lastq = None
            x, y = p3
        elif c in "QT":
            if c == "Q":
                a1, b1, a3, b3 = nums(4)
                q = (ox + a1, oy + b1)
            else:
                a3, b3 = nums(2)
                q = (2 * x - lastq[0], 2 * y - lastq[1]) if lastq else (x, y)
            p3 = (ox + a3, oy + b3)
            c1 = (x + 2 / 3 * (q[0] - x), y + 2 / 3 * (q[1] - y))
            c2 = (p3[0] + 2 / 3 * (q[0] - p3[0]), p3[1] + 2 / 3 * (q[1] - p3[1]))
            if not cur:
                cur = [apply(m, x, y)]
            cur.extend(flat_cubic(apply(m, x, y), apply(m, *c1),
                                  apply(m, *c2), apply(m, *p3)))
            lastq = q
            lastc = None
            x, y = p3
        elif c == "A":
            rx, ry, phi, large, sweep, px, py = nums(7)
            p1 = (ox + px, oy + py)
            if not cur:
                cur = [apply(m, x, y)]
            cur.extend(flat_arc((x, y), rx, ry, phi, int(large), int(sweep),
                                p1, m))
            x, y = p1
            lastc = lastq = None
        else:
            raise ValueError("path command " + cmd)
    flush()
    return subs


def evenodd(rings):
    geom = None
    for r in rings:
        if len(r) < 3:
            continue
        p = Polygon(r)
        if not p.is_valid:
            p = shapely.make_valid(p)
        if p.is_empty:
            continue
        geom = p if geom is None else geom.symmetric_difference(p)
    return geom


CAP = {"round": "round", "butt": "flat", "square": "square"}
JOIN = {"round": "round", "miter": "mitre", "bevel": "bevel"}


def stroke(lines, width, cap, join):
    if width <= 0:
        return None
    return unary_union([
        ln.buffer(width / 2, cap_style=CAP.get(cap, "flat"),
                  join_style=JOIN.get(join, "mitre"), quad_segs=8)
        for ln in lines])


def dashes(p0, p1, on, off):
    total = math.dist(p0, p1)
    if total == 0 or on <= 0:
        return [LineString([p0, p1])]
    out = []
    pos = 0.0
    while pos < total:
        a = pos
        b = min(total, pos + on)
        t0, t1 = a / total, b / total
        out.append(LineString([
            (p0[0] + (p1[0] - p0[0]) * t0, p0[1] + (p1[1] - p0[1]) * t0),
            (p0[0] + (p1[0] - p0[0]) * t1, p0[1] + (p1[1] - p0[1]) * t1)]))
        pos += on + max(off, 1e-9)
    return out


def attr(el, name, inherited, default=None):
    v = el.get(name)
    if v is None:
        st = el.get("style")
        if st:
            for part in st.split(";"):
                if ":" in part:
                    k, val = part.split(":", 1)
                    if k.strip() == name:
                        v = val.strip()
    if v is None:
        v = inherited.get(name, default)
    return v


WHITE = re.compile(
    r"^(white|#fff(fff)?|rgb\(\s*100(\.0+)?%\s*,\s*100(\.0+)?%\s*,\s*100(\.0+)?%\s*\)|rgb\(\s*255\s*,\s*255\s*,\s*255\s*\))$",
    re.I)


def is_white(color, cur):
    c = color
    if c in (None, "currentColor"):
        c = cur
    return bool(c and WHITE.match(c.strip()))


INHERIT = ["fill", "stroke", "stroke-width", "stroke-linecap",
           "stroke-linejoin", "stroke-dasharray"]

_cache = {}


def element_geom(el, tag, m, inh, color):
    """Ink of one drawing element under matrix M, or None."""
    sc = scale_of(m)
    fill = attr(el, "fill", inh, "black")
    strk = attr(el, "stroke", inh, "none")
    sw = float(attr(el, "stroke-width", inh, "1") or 1)
    if strk in (None, "none") or is_white(strk, color):
        sw_eff = 0.0
    else:
        sw_eff = sw * sc
    filled = fill not in (None, "none") and not is_white(fill, color)
    cap = attr(el, "stroke-linecap", inh, "butt")
    join = attr(el, "stroke-linejoin", inh, "miter")
    dash = attr(el, "stroke-dasharray", inh, None)
    parts = []
    if tag == "line":
        x1, y1, x2, y2 = (float(el.get(k, 0)) for k in ("x1", "y1", "x2", "y2"))
        p0, p1 = apply(m, x1, y1), apply(m, x2, y2)
        if dash and dash != "none":
            v = [float(t) for t in re.split(r"[\s,]+", dash.strip()) if t]
            lines = dashes(p0, p1, v[0] * sc, (v[1] if len(v) > 1 else v[0]) * sc)
        else:
            lines = [LineString([p0, p1])] if p0 != p1 else [Point(p0)]
        g = stroke(lines, sw_eff, cap, join)
        if g is not None:
            parts.append(g)
    elif tag == "rect":
        x, y = float(el.get("x", 0)), float(el.get("y", 0))
        w, h = float(el.get("width", 0)), float(el.get("height", 0))
        r = float(el.get("ry", el.get("rx", 0)) or 0)
        r = max(0.0, min(r, w / 2, h / 2))
        if w <= 0 or h <= 0:
            return None
        if r > 0:
            core = box(x + r, y + r, x + w - r, y + h - r) if (w > 2 * r and h > 2 * r) else LineString([(x + r, y + r), (x + w - r, y + h - r)])
            poly = core.buffer(r, quad_segs=8)
        else:
            poly = box(x, y, x + w, y + h)
        poly = affinity.affine_transform(poly, shp(m))
        if filled:
            parts.append(poly)
        if sw_eff > 0:
            parts.append(stroke([poly.exterior], sw_eff, cap, join))
    elif tag in ("polygon", "polyline"):
        v = [float(t) for t in re.split(r"[\s,]+", el.get("points", "").strip()) if t]
        pts = [apply(m, v[k], v[k + 1]) for k in range(0, len(v) - 1, 2)]
        if len(pts) < 2:
            return None
        if filled and tag == "polygon" and len(pts) >= 3:
            p = Polygon(pts)
            if not p.is_valid:
                p = shapely.make_valid(p)
            parts.append(p)
        if sw_eff > 0:
            ln = LinearRing(pts) if (tag == "polygon" and len(pts) >= 3) else LineString(pts)
            parts.append(stroke([ln], sw_eff, cap, join))
    elif tag == "path":
        d = el.get("d", "")
        if not d.strip():
            return None
        key = (d, round(m[0], 9), round(m[1], 9), round(m[2], 9), round(m[3], 9),
               filled, round(sw_eff, 9), cap, join)
        cached = _cache.get(key)
        if cached is None:
            subs = path_subpaths(d, (m[0], m[1], m[2], m[3], 0.0, 0.0))
            g = []
            if filled:
                rings = [pts for pts, _ in subs if len(pts) >= 3]
                e = evenodd(rings)
                if e is not None:
                    g.append(e)
            if sw_eff > 0:
                lines = []
                for pts, closed in subs:
                    if closed and len(pts) >= 3:
                        lines.append(LinearRing(pts))
                    elif len(pts) >= 2:
                        lines.append(LineString(pts))
                if lines:
                    g.append(stroke(lines, sw_eff, cap, join))
            cached = unary_union(g) if g else shapely.Polygon()
            if len(_cache) > 20000:
                _cache.clear()
            _cache[key] = cached
        if cached.is_empty:
            return None
        parts.append(affinity.translate(cached, m[4], m[5]))
    elif tag in ("circle", "ellipse"):
        cx, cy = float(el.get("cx", 0)), float(el.get("cy", 0))
        if tag == "circle":
            rx = ry = float(el.get("r", 0))
        else:
            rx, ry = float(el.get("rx", 0)), float(el.get("ry", 0))
        e = affinity.scale(Point(cx, cy).buffer(1, quad_segs=32), rx, ry)
        e = affinity.affine_transform(e, shp(m))
        if filled:
            parts.append(e)
        if sw_eff > 0:
            parts.append(stroke([e.exterior], sw_eff, cap, join))
    else:
        return None
    parts = [p for p in parts if p is not None and not p.is_empty]
    if not parts:
        return None
    return unary_union(parts) if len(parts) > 1 else parts[0]


SCALE = {}
_glyph_cache = {}


def text_glyph(el, m, unknown):
    """Outline of a text glyph that attrs.ily wrote as <reviewglyph>."""
    path, face = el.get("file"), el.get("face", "0")
    gi, gn = el.get("gi", ""), el.get("gn", "")
    x, y, w = float(el.get("x")), float(el.get("y")), float(el.get("w"))
    size = el.get("size")
    try:
        rings, adv = glyph_rings(path, face, gi, gn)
    except Exception as e:  # noqa: BLE001
        unknown["fonterror"] = unknown.get("fonterror", 0) + 1
        return None
    if rings is None:
        unknown["noglyph"] = unknown.get("noglyph", 0) + 1
        return None
    key = (path, size)
    if w > 0 and adv:
        sc = w / adv
        SCALE.setdefault(key, []).append(sc)
    if not rings:
        return None
    lst = SCALE.get(key)
    if not lst:
        unknown["noscale"] = unknown.get("noscale", 0) + 1
        return None
    sc = sorted(lst)[len(lst) // 2] if len(lst) > 2 else (w / adv if (w > 0 and adv) else lst[-1])
    ck = (path, face, gi, gn, round(sc, 7))
    local = _glyph_cache.get(ck)
    if local is None:
        local = evenodd([[(fx * sc, -fy * sc) for fx, fy in r] for r in rings])
        if local is None:
            local = shapely.Polygon()
        _glyph_cache[ck] = local
    if local.is_empty:
        return None
    mm = compose(m, (1, 0, 0, 1, x, y))
    return affinity.affine_transform(local, shp(mm))


def read_page(path):
    """Grobs of a page: dict id -> {cls, attrs, elems: [geom]}, and the
    page size in SVG units and in mm."""
    tree = ET.parse(path)
    root = tree.getroot()
    vb = [float(v) for v in root.get("viewBox").split()]
    width_mm = float(re.match(r"[\d.]+", root.get("width")).group(0))
    objs = {}
    order = []
    unknown = {}
    counter = [0]

    def walk(el, m, inh, color, grob):
        tag = el.tag.replace(SVGNS, "")
        m = compose(m, parse_transform(el.get("transform")))
        inh = dict(inh)
        for k in INHERIT:
            v = el.get(k)
            if v is not None:
                inh[k] = v
        if el.get("color"):
            color = el.get("color")
        if tag == "g" and el.get("data-id") is not None:
            gid = el.get("data-id")
            if gid not in objs:
                objs[gid] = {"cls": el.get("class", "?"),
                             "loc": el.get("data-loc", ""),
                             "sys": el.get("data-sys", ""),
                             "staff": el.get("data-staff", ""),
                             "det": el.get("data-detail", ""),
                             "elems": [], "text": []}
                order.append(gid)
            grob = gid
        if tag in ("line", "rect", "polygon", "polyline", "path", "circle",
                   "ellipse"):
            g = element_geom(el, tag, m, inh, color)
            if g is not None:
                if grob is None:
                    counter[0] += 1
                    gid = "markup%d" % counter[0]
                    objs[gid] = {"cls": "Markup", "loc": "", "sys": "",
                                 "staff": "", "det": "", "elems": [],
                                 "text": []}
                    order.append(gid)
                    objs[gid]["elems"].append(g)
                else:
                    objs[grob]["elems"].append(g)
        elif tag == "reviewglyph":
            g = text_glyph(el, m, unknown)
            if g is not None:
                if grob is None:
                    counter[0] += 1
                    gid = "markup%d" % counter[0]
                    objs[gid] = {"cls": "Markup", "loc": "", "sys": "",
                                 "staff": "", "det": "", "elems": [],
                                 "text": []}
                    order.append(gid)
                    grob_t = gid
                else:
                    grob_t = grob
                objs[grob_t]["elems"].append(g)
                objs[grob_t].setdefault("text", []).append(g)
        elif tag in ("text", "use", "image", "tspan", "reviewglyphunknown"):
            unknown[tag] = unknown.get(tag, 0) + 1
        for ch in el:
            if ch.tag.replace(SVGNS, "") in ("style", "defs", "title", "desc"):
                continue
            walk(ch, m, inh, color, grob)

    walk(root, (1, 0, 0, 1, -vb[0], -vb[1]), {}, None, None)
    return objs, order, vb, width_mm, unknown


def kind_name(o):
    cls, det = o["cls"], o["det"]
    if cls in ("Accidental", "AccidentalCautionary", "AccidentalSuggestion"):
        return det.replace("accidentals.", "") or "accidental"
    if cls == "Script":
        m = re.findall(r"[a-z]+", det)
        if m:
            n = m[0]
            for pre in ("d", "u"):
                if n.startswith(pre) and n[1:] in (
                        "fermata", "staccatissimo", "marcato", "portato",
                        "tenuto"):
                    n = n[1:]
            return n
        return "script"
    if cls == "DynamicText":
        return "dynamic " + det
    if cls == "StaffSymbol":
        return "staff line"
    if cls == "LedgerLineSpanner":
        return "ledger line"
    if cls == "TextScript":
        return "text"
    return re.sub(r"(?<=[a-z])(?=[A-Z])", " ", cls).lower()


def analyse(job):
    paper, filebase, page, path = job
    objs, order, vb, width_mm, unknown = read_page(path)
    ss_mm = width_mm / vb[2]
    pt = ss_mm / 25.4 * 72  # points per SVG unit
    W, H = vb[2], vb[3]
    items = []  # (gid, geom)
    for gid in order:
        o = objs[gid]
        if not o["elems"]:
            continue
        o["geom"] = unary_union(o["elems"]) if len(o["elems"]) > 1 else o["elems"][0]
        items.append(gid)
    geoms = [objs[g]["geom"] for g in items]
    tree = shapely.STRtree(geoms)
    pairs = tree.query(geoms, predicate="dwithin", distance=NEAR)
    heads = [g for g in items if objs[g]["cls"] == "NoteHead"]
    head_tree = shapely.STRtree([objs[g]["geom"] for g in heads]) if heads else None
    contacts = []
    near = []
    seen = set()
    for i, j in zip(*pairs):
        if i >= j:
            continue
        a, b = objs[items[i]], objs[items[j]]
        if a["cls"] == "Markup" and b["cls"] == "Markup":
            continue
        if frozenset((a["cls"], b["cls"])) in NORMAL:
            continue
        ga, gb = a["geom"], b["geom"]
        dist = ga.distance(gb)
        if dist > NEAR:
            continue
        inter = ga.intersection(gb) if dist <= EPS else None
        area = inter.area if inter is not None and not inter.is_empty else 0.0
        if inter is not None and not inter.is_empty:
            cpt = inter.representative_point() if area > 0 else inter.centroid
            if cpt.is_empty:
                cpt = nearest_points(ga, gb)[0]
        else:
            pa, pb = nearest_points(ga, gb)
            cpt = Point((pa.x + pb.x) / 2, (pa.y + pb.y) / 2)
        rec = {"paper": paper, "file": filebase, "page": page,
               "a": a["cls"], "b": b["cls"], "ka": kind_name(a),
               "kb": kind_name(b), "la": a["loc"], "lb": b["loc"],
               "da": a["det"], "db": b["det"], "dist": round(dist, 5),
               "area": round(area, 6), "x": round(cpt.x * pt, 2),
               "y": round(cpt.y * pt, 2)}
        # Lines of a staff or ledger lines touched, top first
        for side, o, other in (("a", a, gb), ("b", b, ga)):
            if o["cls"] in ("StaffSymbol", "LedgerLineSpanner"):
                ys = []
                for e in o["elems"]:
                    c = e.centroid.y
                    ys.append((c, e))
                ys.sort(key=lambda t: t[0])
                touched = [k for k, (c, e) in enumerate(ys)
                           if e.distance(other) <= EPS]
                rec["lines_" + side] = touched
                rec["nlines_" + side] = len(ys)
                if o["cls"] == "StaffSymbol":
                    oth = gb if side == "a" else ga
                    top, bot = ys[0][0], ys[-1][0]
                    obb = oth.bounds
                    rec["inside"] = bool(obb[1] > top and obb[3] < bot)
        # Slur ends
        for side, o, og, other in (("a", a, ga, gb), ("b", b, gb, ga)):
            if o["cls"] in SLURS:
                x0, _, x1, _ = og.bounds
                rec["slur_end"] = min(abs(cpt.x - x0), abs(cpt.x - x1)) < 0.75
        # Whether the text of an object, as "cresc." of a text spanner,
        # takes part in the contact, and not only its lines
        for side, o, other in (("a", a, gb), ("b", b, ga)):
            if o.get("text") and len(o["text"]) < len(o["elems"]):
                rec["text_" + side] = any(g.distance(other) <= EPS
                                          for g in o["text"])
        if head_tree is not None:
            k = head_tree.nearest(cpt)
            rec["head"] = objs[heads[k]]["loc"]
        if dist <= EPS:
            contacts.append(rec)
        else:
            near.append(rec)
    # Staves and systems
    staves = {}
    for g in items:
        o = objs[g]
        if o["cls"] != "StaffSymbol":
            continue
        ys = sorted(e.centroid.y for e in o["elems"])
        xs = o["geom"].bounds
        if len(ys) >= 2:
            sp = sorted(ys[k + 1] - ys[k] for k in range(len(ys) - 1))
            staves[g] = {"sys": o["sys"], "top": ys[0], "bot": ys[-1],
                         "n": len(ys), "space": sp[len(sp) // 2],
                         "x0": xs[0], "x1": xs[2]}
        else:
            staves[g] = {"sys": o["sys"], "top": ys[0], "bot": ys[0],
                         "n": len(ys), "space": None, "x0": xs[0], "x1": xs[2]}
    systems = {}
    for s in staves.values():
        systems.setdefault(s["sys"], []).append(s)
    sysl = []
    for sid, ss in systems.items():
        ss.sort(key=lambda s: s["top"])
        # Merge pieces of one staff at the same height
        merged = []
        for s in ss:
            if merged and abs(merged[-1]["top"] - s["top"]) < 0.01:
                merged[-1] = dict(merged[-1], x0=min(merged[-1]["x0"], s["x0"]),
                                  x1=max(merged[-1]["x1"], s["x1"]))
            else:
                merged.append(s)
        sysl.append(merged)
    sysl.sort(key=lambda ss: ss[0]["top"])
    staff_gaps = []
    for ss in sysl:
        for k in range(len(ss) - 1):
            staff_gaps.append(round(ss[k + 1]["top"] - ss[k]["bot"], 4))
    system_gaps = [round(sysl[k + 1][0]["top"] - sysl[k][-1]["bot"], 4)
                   for k in range(len(sysl) - 1)]
    spaces = [s["space"] for s in staves.values() if s["space"]]
    # Ink past the edges of the paper, and past the right end of the staff
    # lines of its system
    past = []
    right = {}
    for ss in sysl:
        for s in ss:
            right[s["sys"]] = max(right.get(s["sys"], -1e9), s["x1"])
    beyond = []
    for g in items:
        o = objs[g]
        x0, y0, x1, y1 = o["geom"].bounds
        if x0 < 0 or y0 < 0 or x1 > W or y1 > H:
            past.append({"cls": o["cls"], "loc": o["loc"], "det": o["det"],
                         "x0": round(x0 * pt, 2), "y0": round(y0 * pt, 2),
                         "x1": round(x1 * pt, 2), "y1": round(y1 * pt, 2),
                         "W": round(W * pt, 2), "H": round(H * pt, 2)})
        r = right.get(o["sys"])
        if r is not None and x1 > r + 0.5 and o["cls"] not in ("Markup",):
            beyond.append({"cls": o["cls"], "loc": o["loc"], "det": o["det"],
                           "x1": round(x1 * pt, 2), "staff_end": round(r * pt, 2)})
    pageinfo = {"paper": paper, "file": filebase, "page": page,
                "W_pt": round(W * pt, 2), "H_pt": round(H * pt, 2),
                "unit_mm": ss_mm, "spaces": sorted(set(round(s, 4) for s in spaces)),
                "systems": len(sysl), "staves": [len(ss) for ss in sysl],
                "staff_gaps": staff_gaps, "system_gaps": system_gaps,
                "past": past, "beyond": beyond, "unknown": unknown,
                "grobs": len(items)}
    return contacts, near, pageinfo


def main():
    out = sys.argv[1]
    jobs = []
    for arg in sys.argv[2:]:
        paper, filebase, page, path = arg.split(":", 3)
        jobs.append((paper, filebase, int(page), path))
    with multiprocessing.Pool() as pool, \
            open(out + "/contacts.jsonl", "w") as fc, \
            open(out + "/near.jsonl", "w") as fn, \
            open(out + "/pages.jsonl", "w") as fp:
        for contacts, near, page in pool.imap(analyse, jobs, chunksize=1):
            for c in contacts:
                fc.write(json.dumps(c) + "\n")
            for c in near:
                fn.write(json.dumps(c) + "\n")
            fp.write(json.dumps(page) + "\n")


if __name__ == "__main__":
    main()
