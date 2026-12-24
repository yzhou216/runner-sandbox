# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Measure ink contacts, staves, gaps, and edges of LilyPond PDFs.

Usage: inkmeasure.py OUTDIR PDF...

Each glyph is the outline of its embedded font, placed as MuPDF places it,
and each drawn path is its fill and its stroke with the stroke's width, caps,
joins, and dashes.  White ink is whiteout, not ink.  A contact is a pair of
objects whose ink shares any point, with no threshold, minus pairs that
touch by design (see by_design).  Each object takes the source location of
the smallest point-and-click link around it, and each contact the location
of the nearest note head.  Writes contacts.tsv, staves.tsv, gaps.tsv,
edges.tsv, and objects.tsv (counts) to OUTDIR.
"""

import io
import math
import os
import re
import sys
from collections import defaultdict

import pymupdf
import shapely
from fontTools.cffLib import CFFFontSet
from fontTools.pens.basePen import BasePen
from fontTools.ttLib import TTFont
from shapely import affinity
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.ops import unary_union

TOL = 0.004  # flattening tolerance in points


def flatten_cubic(p0, p1, p2, p3, tol=TOL):
    # Number of segments from the control polygon's second difference
    d = max(
        math.hypot(p0[0] - 2 * p1[0] + p2[0], p0[1] - 2 * p1[1] + p2[1]),
        math.hypot(p1[0] - 2 * p2[0] + p3[0], p1[1] - 2 * p2[1] + p3[1]),
    )
    n = max(1, min(400, int(math.ceil(math.sqrt(0.75 * d / tol)))))
    out = []
    for i in range(1, n + 1):
        t = i / n
        mt = 1 - t
        out.append(
            (
                mt**3 * p0[0] + 3 * mt * mt * t * p1[0] + 3 * mt * t * t * p2[0] + t**3 * p3[0],
                mt**3 * p0[1] + 3 * mt * mt * t * p1[1] + 3 * mt * t * t * p2[1] + t**3 * p3[1],
            )
        )
    return out


class ContourPen(BasePen):
    def __init__(self, glyphset, scale):
        super().__init__(glyphset)
        self.contours = []
        self.cur = None
        self.scale = scale  # glyph units per point, for the tolerance

    def _moveTo(self, p):
        self.cur = [p]
        self.contours.append(self.cur)

    def _lineTo(self, p):
        self.cur.append(p)

    def _curveToOne(self, p1, p2, p3):
        p0 = self.cur[-1]
        self.cur.extend(flatten_cubic(p0, p1, p2, p3, TOL * self.scale))

    def _qCurveToOne(self, p1, p2):
        p0 = self.cur[-1]
        c1 = (p0[0] + 2 / 3 * (p1[0] - p0[0]), p0[1] + 2 / 3 * (p1[1] - p0[1]))
        c2 = (p2[0] + 2 / 3 * (p1[0] - p2[0]), p2[1] + 2 / 3 * (p1[1] - p2[1]))
        self.cur.extend(flatten_cubic(p0, c1, c2, p2, TOL * self.scale))

    def _closePath(self):
        self.cur = None

    def _endPath(self):
        self.cur = None


def signed_area(pts):
    return 0.5 * sum(
        pts[i][0] * pts[(i + 1) % len(pts)][1] - pts[(i + 1) % len(pts)][0] * pts[i][1]
        for i in range(len(pts))
    )


def nonzero_polygon(contours):
    """Union of the contours that wind like the largest, minus the others."""
    rings = [c for c in contours if len(c) >= 3]
    if not rings:
        return Polygon()
    rings.sort(key=lambda c: -abs(signed_area(c)))
    sign = math.copysign(1, signed_area(rings[0]))
    pos, neg = [], []
    for c in rings:
        p = Polygon(c).buffer(0)
        if p.is_empty:
            continue
        (pos if math.copysign(1, signed_area(c)) == sign else neg).append(p)
    g = unary_union(pos)
    if neg:
        g = g.difference(unary_union(neg))
    return g


class Fonts:
    def __init__(self, doc):
        self.doc = doc
        self.by_name = {}
        self.cache = {}

    def load_page(self, page):
        for f in page.get_fonts(full=True):
            xref, base = f[0], f[3]
            short = base.split("+", 1)[-1]
            if short in self.by_name:
                continue
            _, ext, _, buf = self.doc.extract_font(xref)
            if ext == "cff":
                cs = CFFFontSet()
                cs.decompile(io.BytesIO(buf), None)
                top = cs[cs.fontNames[0]]
                self.by_name[short] = (top.charset, top.FontMatrix, top.CharStrings, 1000)
            elif ext in ("ttf", "otf"):
                tt = TTFont(io.BytesIO(buf))
                upem = tt["head"].unitsPerEm
                self.by_name[short] = (tt.getGlyphOrder(), [1 / upem, 0, 0, 1 / upem, 0, 0], tt.getGlyphSet(), upem)
            else:
                self.by_name[short] = None

    def glyph(self, font, gid):
        key = (font, gid)
        if key in self.cache:
            return self.cache[key]
        f = self.by_name.get(font)
        res = (None, None, None)
        if f:
            order, fm, gs, upem = f
            name = order[gid] if gid < len(order) else None
            if name is not None and name in gs:
                pen = ContourPen(gs, 1 / fm[0] / 20.0)
                gs[name].draw(pen)
                res = (name, nonzero_polygon(pen.contours), fm)
            else:
                res = (name, None, fm)
        self.cache[key] = res
        return res


def parse_dashes(s):
    m = re.match(r"\[\s*([^\]]*)\]\s*([-\d.]+)", s or "")
    if not m:
        return None
    arr = [float(v) for v in m.group(1).split()]
    if not arr or all(v == 0 for v in arr):
        return None
    return arr, float(m.group(2))


def dash_line(coords, arr, phase):
    if len(arr) % 2:
        arr = arr * 2
    segs = []
    line = LineString(coords)
    total = line.length
    pos = -phase
    i = 0
    while pos < total:
        on = arr[i % len(arr)]
        off = arr[(i + 1) % len(arr)]
        a, b = max(pos, 0), min(pos + on, total)
        if b > a or (on == 0 and 0 <= a <= total):
            segs.append(shapely.ops.substring(line, a, b))
        pos += on + off
        i += 2
        if on + off <= 0:
            break
    return segs


def path_subpaths(items):
    subs = []
    cur = None
    for it in items:
        op = it[0]
        if op == "re":
            r = it[1]
            subs.append(([(r.x0, r.y0), (r.x1, r.y0), (r.x1, r.y1), (r.x0, r.y1), (r.x0, r.y0)], True))
            cur = None
            continue
        if op == "qu":
            q = it[1]
            subs.append(([(q.ul.x, q.ul.y), (q.ur.x, q.ur.y), (q.lr.x, q.lr.y), (q.ll.x, q.ll.y), (q.ul.x, q.ul.y)], True))
            cur = None
            continue
        start = (it[1].x, it[1].y)
        if cur is None or math.hypot(cur[0][-1][0] - start[0], cur[0][-1][1] - start[1]) > 1e-6:
            cur = ([start], False)
            subs.append(cur)
        if op == "l":
            cur[0].append((it[2].x, it[2].y))
        elif op == "c":
            cur[0].extend(flatten_cubic(start, (it[2].x, it[2].y), (it[3].x, it[3].y), (it[4].x, it[4].y)))
    return subs


def item_key(it):
    out = [it[0]]
    for v in it[1:]:
        if hasattr(v, "x0"):
            out += [round(v.x0, 3), round(v.y0, 3), round(v.x1, 3), round(v.y1, 3)]
        elif hasattr(v, "ul"):
            out += [round(c, 3) for pt in (v.ul, v.ur, v.ll, v.lr) for c in (pt.x, pt.y)]
        elif hasattr(v, "x"):
            out += [round(v.x, 3), round(v.y, 3)]
    return tuple(out)


def same_path(a, b):
    ta, tb = a.get("type") or "", b.get("type") or ""
    if {ta, tb} != {"f", "s"}:
        return False
    if b["seqno"] != a["seqno"] + 1:
        return False
    ka = [item_key(i) for i in a["items"]]
    kb = [item_key(i) for i in b["items"]]
    if len(ka) != len(kb):
        return False
    for x, y in zip(ka, kb):
        if len(x) != len(y) or x[0] != y[0]:
            return False
        if any(abs(u - v) > 0.02 for u, v in zip(x[1:], y[1:])):
            return False
    return True


def drawing_geometry(d):
    subs = path_subpaths(d["items"])
    parts = []
    has_curve = any(it[0] == "c" for it in d["items"])
    t = d.get("type") or ""
    if "f" in t:
        rings = [pts for pts, _ in subs if len(pts) >= 3]
        if rings:
            if d.get("even_odd"):
                g = Polygon()
                for r in rings:
                    g = g.symmetric_difference(Polygon(r).buffer(0))
                parts.append(g)
            else:
                parts.append(nonzero_polygon(rings))
    if "s" in t:
        w = d.get("width") or 0.0
        caps = d.get("lineCap") or (0, 0, 0)
        cap = {0: "flat", 1: "round", 2: "square"}.get(caps[0] if isinstance(caps, (tuple, list)) else caps, "flat")
        lj = d.get("lineJoin", 0)
        join = {0: "mitre", 1: "round", 2: "bevel"}.get(int(lj) if lj is not None else 0, "mitre")
        dash = parse_dashes(d.get("dashes"))
        closed = d.get("closePath")
        for pts, is_rect in subs:
            if len(pts) == 1:
                pts = pts * 2
            if closed and not is_rect and len(pts) >= 3 and pts[0] != pts[-1]:
                pts = pts + [pts[0]]
            lines = [pts]
            if dash:
                lines = [list(s.coords) for s in dash_line(pts, *dash) if not s.is_empty]
            for ln in lines:
                if len(ln) == 1:
                    ln = ln * 2
                if w <= 0:
                    parts.append(LineString(ln) if len(set(ln)) > 1 else Point(ln[0]))
                else:
                    if len(set(ln)) == 1:
                        parts.append(Point(ln[0]).buffer(w / 2) if cap == "round" else
                                     (box(ln[0][0] - w / 2, ln[0][1] - w / 2, ln[0][0] + w / 2, ln[0][1] + w / 2) if cap == "square" else Polygon()))
                    else:
                        parts.append(LineString(ln).buffer(w / 2, cap_style=cap, join_style=join, mitre_limit=10.0, quad_segs=16))
    parts = [p for p in parts if p is not None and not p.is_empty]
    if not parts:
        return None, has_curve, subs
    return unary_union(parts), has_curve, subs


def is_white(c):
    return c is not None and len(c) >= 3 and all(v > 0.99 for v in c[:3])


DIGITS = {"zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"}


def glyph_class(font, name):
    if font.startswith("Emmentaler-Brace"):
        return "brace"
    if font.startswith("Emmentaler"):
        if name is None:
            return "emm"
        if name.startswith("noteheads."):
            return "head"
        if name.startswith("accidentals."):
            return "acc"
        if name.startswith("flags.") and "grace" in name:
            return "slash"
        if name.startswith("flags."):
            return "flag"
        if name.startswith("rests."):
            return "rest"
        if name.startswith("dots."):
            return "dot"
        if name.startswith("clefs."):
            return "clef"
        if name.startswith("timesig."):
            return "timesig"
        if name in ("scripts.arpeggio", "scripts.arpeggio.arrow.1", "scripts.arpeggio.arrow.M1"):
            return "arpeggio"
        if name == "scripts.trill_element" or name.startswith("scripts.trilelement"):
            return "trillline"
        if name.startswith("scripts."):
            return "script"
        if name.startswith("pedal."):
            return "pedal"
        if name.startswith("brackettips."):
            return "brackettip"
        if name.replace("fattened.", "").split(".")[0] in DIGITS:
            return "edigit"
        if name in ("p", "f", "m", "r", "s", "z", "n"):
            return "dyn"
        if name.startswith("ties.lyric"):
            return "text"
        return "emm"
    return "text"


def classify_path(g, d, subs, has_curve, ss):
    if g is None:
        return "none"
    x0, y0, x1, y1 = g.bounds
    w, h = x1 - x0, y1 - y0
    t = d.get("type") or ""
    items = d["items"]
    if is_white(d.get("fill")) and "f" in t and not ("s" in t and not is_white(d.get("color"))):
        return "white"
    if t == "s" and is_white(d.get("color")):
        return "white"
    if has_curve and "f" in t:
        return "curve"
    if has_curve and t == "s" and abs(w - h) < 0.15 * max(w, h, 1e-6):
        return "circle"
    if ss:
        if h <= 0.35 * ss and w >= 6 * ss and t == "s" and len(items) == 1 and items[0][0] == "l":
            return "hline"
        if h <= 0.45 * ss and w < 6 * ss and abs(len(items)) <= 2 and w > 0.8 * ss:
            return "ledger"
        if t == "s" and len(items) == 1 and items[0][0] == "l" and w <= 0.9 * ss and h > 2 * w and (d.get("width") or 0) >= 0.15 * ss:
            return "barline"
        if w <= 0.25 * ss and h >= 0.9 * ss:
            return "stem"
        if w <= 0.9 * ss and h >= 3.5 * ss:
            return "barline"
        if "f" in t and not has_curve and w > 0.5 * ss:
            npts = sum(len(p) for p, _ in subs)
            if npts in (4, 5) and h <= 0.7 * ss + w * 2:
                return "beam"
            return "fill"
    return "line"


def norm_uri(u):
    m = re.match(r"textedit://(.*):(\d+):(\d+):(\d+)$", u or "")
    if not m:
        return None
    path = m.group(1)
    mm = re.search(r"/ly/[^/]+/(.*)$", path)
    rel = mm.group(1) if mm else os.path.basename(path)
    return f"{rel}:{m.group(2)}:{m.group(3)}"


class Obj:
    __slots__ = ("i", "cls", "name", "geom", "bounds", "seq", "span", "baseline", "loc", "font", "x", "y")


def page_objects(page, fonts):
    fonts.load_page(page)
    objs = []
    whites = []

    def add(cls, name, geom, seq, span=None, baseline=None, font=""):
        if geom is None or geom.is_empty:
            return
        o = Obj()
        o.i = len(objs)
        o.cls, o.name, o.geom, o.seq, o.span, o.baseline, o.font = cls, name, geom, seq, span, baseline, font
        o.bounds = geom.bounds
        o.loc = None
        objs.append(o)

    for si, s in enumerate(page.get_texttrace()):
        if s.get("type") == 3:
            continue
        dx, dy = s["dir"]
        up = (dy, -dx)
        white = is_white(s.get("color"))
        for (u, gid, org, bb) in s["chars"]:
            name, poly, fm = fonts.glyph(s["font"], gid)
            if poly is None or poly.is_empty:
                continue
            sz = s["size"]
            a = sz * fm[0]
            b = sz * fm[3]
            # page = origin + a*gx*dir + b*gy*up
            g = affinity.affine_transform(poly, [a * dx, b * up[0], a * dy, b * up[1], org[0], org[1]])
            cls = glyph_class(s["font"], name)
            if white:
                whites.append((g, s["seqno"]))
                continue
            add(cls, name, g, s["seqno"], span=si, baseline=round(org[1], 2), font=s["font"])
    drawings = page.get_drawings()
    # Ghostscript writes a filled and stroked path as a fill and then a
    # stroke of the same path: one object
    merged = []
    for d in drawings:
        if merged and same_path(merged[-1], d):
            prev = dict(merged[-1])
            prev["type"] = "fs"
            prev["width"] = d.get("width") if "s" in (d.get("type") or "") else prev.get("width")
            for k in ("color", "lineCap", "lineJoin", "dashes", "closePath"):
                if "s" in (d.get("type") or ""):
                    prev[k] = d.get(k)
            if "f" in (d.get("type") or ""):
                prev["fill"] = d.get("fill")
                prev["even_odd"] = d.get("even_odd")
            prev["seqno"] = d["seqno"]
            merged[-1] = prev
        else:
            merged.append(d)
    pending = []
    for d in merged:
        g, has_curve, subs = drawing_geometry(d)
        pending.append((d, g, has_curve, subs))
    # Staff space from runs of five equally spaced long horizontal lines
    hl = sorted(
        (round(d["rect"].y0, 2), round(d["rect"].x0, 1), round(d["rect"].x1, 1))
        for d, g, hc, sb in pending
        if g is not None and (d.get("type") == "s") and d["rect"].height < 0.01 and d["rect"].width > 50
    )
    spacings = [b[0] - a[0] for a, b in zip(hl, hl[1:]) if a[1:] == b[1:] and 2 < b[0] - a[0] < 12]
    ss_page = sorted(spacings)[len(spacings) // 2] if spacings else None
    for d, g, has_curve, subs in pending:
        cls = classify_path(g, d, subs, has_curve, ss_page)
        if cls == "white":
            whites.append((g, d["seqno"]))
            continue
        add(cls, None, g, d["seqno"])
    # Staff lines: four or more horizontal lines of one length, evenly
    # spaced; any other long horizontal line is a spanner's line
    hls = [o for o in objs if o.cls == "hline"]
    groups = defaultdict(list)
    for o in hls:
        groups[(round(o.bounds[0], 1), round(o.bounds[2], 1))].append(o)
    for key, ls in groups.items():
        ls.sort(key=lambda o: o.bounds[1])
        ys = [(o.bounds[1] + o.bounds[3]) / 2 for o in ls]
        mark = [False] * len(ls)
        i = 0
        while i < len(ls):
            j = i + 1
            while j < len(ls) and (j == i + 1 or abs((ys[j] - ys[j - 1]) - (ys[i + 1] - ys[i])) < 0.05) and 1 < ys[j] - ys[j - 1] < 15:
                j += 1
            if j - i >= 4:
                for k in range(i, j):
                    mark[k] = True
                i = j
            else:
                i += 1
        for o, m in zip(ls, mark):
            o.cls = "staffline" if m else "line"
    return objs, whites, ss_page


def find_staves(objs):
    lines = [o for o in objs if o.cls == "staffline"]
    by = defaultdict(list)
    for o in lines:
        x0, y0, x1, y1 = o.bounds
        by[(round(x0, 1), round(x1, 1))].append(((y0 + y1) / 2, o))
    staves = []
    for (x0, x1), ls in by.items():
        ls.sort(key=lambda t: t[0])
        i = 0
        while i + 3 < len(ls):
            j = i + 1
            while j < len(ls) and (j == i + 1 or abs((ls[j][0] - ls[j - 1][0]) - (ls[i + 1][0] - ls[i][0])) < 0.05) and 1 < ls[j][0] - ls[j - 1][0] < 15:
                j += 1
            if j - i >= 4:
                ys = [t[0] for t in ls[i:j]]
                if j - i > 6:
                    j = i + 5
                    ys = ys[:5]
                staves.append({"x0": x0, "x1": x1, "top": ys[0], "bot": ys[-1], "ss": (ys[-1] - ys[0]) / (len(ys) - 1), "nlines": len(ys), "lines": [t[1] for t in ls[i:j]]})
                i = j
            else:
                i += 1
    staves.sort(key=lambda s: (s["top"], s["x0"]))
    return staves


def staff_of(staves, x, y):
    for s in staves:
        if s["x0"] - 2 <= x <= s["x1"] + 2 and s["top"] - 0.01 <= y <= s["bot"] + 0.01:
            return s
    return None


def nearest_staff(staves, x, y):
    best = None
    for s in staves:
        if s["x0"] - 30 <= x <= s["x1"] + 30:
            dist = 0 if s["top"] <= y <= s["bot"] else min(abs(y - s["top"]), abs(y - s["bot"]))
            if best is None or dist < best[0]:
                best = (dist, s)
    return best[1] if best else None


def by_design(a, b, staves):
    ca, cb = a.cls, b.cls
    pair = {ca, cb}
    if ca == cb and a.name == b.name and all(abs(p - q) < 0.02 for p, q in zip(a.bounds, b.bounds)):
        return True  # one mark drawn twice in the same place
    if ca == cb == "line" and a.loc and a.loc == b.loc:
        return True  # parts of one spanner, as the lines of a hairpin
    if pair == {"curve", "barline"}:
        return True  # a slur or tie across a bar line
    if "brackettip" in pair and (pair & {"stem", "barline", "fill", "line", "brace"}):
        return True  # the tips of a system start bracket on its bar
    if pair == {"arpeggio"}:
        return True  # segments of one arpeggio
    if "circle" in pair and (pair & {"edigit", "text"}):
        o = a if a.cls != "circle" else b
        c = b if a.cls != "circle" else a
        if c.geom.convex_hull.contains(o.geom.centroid):
            return True  # the number in its circle
    if pair <= {"line", "stem", "barline", "ledger"} and pair != {"ledger", "stem"}:
        # Corner of a polyline or a box, where two strokes meet at their ends
        p = a.geom.intersection(b.geom).centroid
        def at_end(o):
            x0, y0, x1, y1 = o.bounds
            return (min(abs(p.x - x0), abs(p.x - x1)) < 0.8 and min(abs(p.y - y0), abs(p.y - y1)) < 0.8)
        if at_end(a) and at_end(b):
            return True
    if "clef" in pair and (pair & {"text", "edigit"}):
        o = a if a.cls != "clef" else b
        if (o.name or "") in DIGITS:
            return True  # the octave digit of a clef
    if "barline" in pair and "line" in pair:
        o = a if ca == "line" else b
        x0, y0, x1, y1 = o.bounds
        if x1 - x0 > 2 * (y1 - y0) or (x1 - x0 > 3):
            return True  # a hairpin or spanner line across a bar line
    if ca > cb:
        a, b, ca, cb = b, a, cb, ca
    # a.cls <= b.cls alphabetically from here
    inter = a.geom.intersection(b.geom)
    if ca == "staffline" or cb == "staffline":
        other = b if ca == "staffline" else a
        oc = other.cls
        if oc in ("head", "acc", "clef", "timesig", "rest", "stem", "beam", "flag", "slash", "curve", "barline",
                  "brace", "brackettip", "arpeggio", "ledger", "staffline", "fill"):
            return True
        if oc in ("edigit", "circle") or (oc == "text" and other.name in DIGITS):
            cx, cy = other.geom.centroid.x, other.geom.centroid.y
            st = nearest_staff(staves, cx, cy)
            margin = 0.6 if oc in ("edigit", "circle") else 0.0
            if st and st["top"] - margin * st["ss"] < cy < st["bot"] + margin * st["ss"]:
                return True  # a fingering or string number beside its note
        if oc == "line":
            x0, y0, x1, y1 = other.bounds
            if x1 - x0 < 1.0 and y1 - y0 > 3:
                return True  # vertical rule, as a system start bar
        return False
    if "ledger" in pair:
        other = b if ca == "ledger" else a
        oc = other.cls
        if oc in ("head", "stem"):
            return True
        if oc == "curve":
            # The end of a slur or tie at the ledger line of its note
            p = inter.centroid
            cx0, cy0, cx1, cy1 = other.bounds
            return min(abs(p.x - cx0), abs(p.x - cx1)) < 3.0
        if oc == "ledger":
            return abs((a.bounds[1] + a.bounds[3]) - (b.bounds[1] + b.bounds[3])) < 0.05
        if oc == "line":
            p = inter.centroid
            def at_end(o):
                x0, y0, x1, y1 = o.bounds
                return (min(abs(p.x - x0), abs(p.x - x1)) < 0.8 and min(abs(p.y - y0), abs(p.y - y1)) < 0.8)
            return at_end(a) and at_end(b)  # the hook of a bracket
        return False
    if pair == {"head", "stem"}:
        h = a if ca == "head" else b
        s = b if ca == "head" else a
        hx0, hy0, hx1, hy1 = h.bounds
        sx0, sy0, sx1, sy1 = s.bounds
        sw = sx1 - sx0
        near_left = abs(sx0 - hx0) <= sw + 0.3
        near_right = abs(sx1 - hx1) <= sw + 0.3
        # The stem ends at the head, or passes through a chord's head on its side
        return near_left or near_right
    if pair == {"head"}:
        # Heads of one column, as a chord's thirds, or on either side of
        # its stem, as a second
        ox = min(a.bounds[2], b.bounds[2]) - max(a.bounds[0], b.bounds[0])
        w = min(a.bounds[2] - a.bounds[0], b.bounds[2] - b.bounds[0])
        column = (abs(a.bounds[0] - b.bounds[0]) < 0.05 or abs(a.bounds[2] - b.bounds[2]) < 0.05
                  or abs((a.bounds[0] + a.bounds[2]) - (b.bounds[0] + b.bounds[2])) < 0.2)
        st = nearest_staff(staves, a.geom.centroid.x, a.geom.centroid.y)
        sp = st["ss"] if st else 4.5
        dy = abs((a.bounds[1] + a.bounds[3]) - (b.bounds[1] + b.bounds[3])) / 2
        # A second, of one chord or of two voices, side by side
        second = dy <= 0.55 * sp and ox <= 0.5 * w
        return column or second
    if pair in ({"stem", "flag"}, {"stem", "slash"}, {"flag", "slash"}):
        return True
    if pair == {"flag", "head"}:
        # A flag on a short stem meets the head of its own note
        f = a if ca == "flag" else b
        h = b if ca == "flag" else a
        fx0 = f.bounds[0]
        return abs(fx0 - h.bounds[0]) < 0.6 or abs(fx0 - h.bounds[2]) < 1.0
    if pair == {"beam", "stem"}:
        s = a if ca == "stem" else b
        bm = b if ca == "stem" else a
        sx0, sy0, sx1, sy1 = s.bounds
        st = nearest_staff(staves, (sx0 + sx1) / 2, (sy0 + sy1) / 2)
        reach = 3.2 * (st["ss"] if st else 4.5)
        # The stem ends at the outer beam of its group, within the reach of
        # the beams that it crosses
        top = box(sx0 - 0.05, sy0 - 0.3, sx1 + 0.05, sy0 + reach)
        bot = box(sx0 - 0.05, sy1 - reach, sx1 + 0.05, sy1 + 0.3)
        if bm.geom.intersects(top) or bm.geom.intersects(bot):
            return True
        bx0, by0, bx1, by1 = bm.bounds
        if bx1 - bx0 < 9 and sx0 >= bx0 - 0.5 and sx1 <= bx1 + 0.5:
            return True  # tremolo stroke across its stem
        return False
    if pair == {"stem"}:
        return abs(a.bounds[0] - b.bounds[0]) < 0.05 and abs(a.bounds[2] - b.bounds[2]) < 0.05
    if pair == {"curve", "stem"}:
        c = a if ca == "curve" else b
        s = b if ca == "curve" else a
        cx0, cy0, cx1, cy1 = c.bounds
        p = inter.centroid
        return min(abs(p.x - cx0), abs(p.x - cx1)) < 2.5
    if pair == {"barline"}:
        return abs((a.bounds[0] + a.bounds[2]) - (b.bounds[0] + b.bounds[2])) < 0.2
    if "barline" in pair and (pair & {"brace", "brackettip", "line"}):
        o = a if a.cls != "barline" else b
        x0, y0, x1, y1 = o.bounds
        if o.cls != "line" or (x1 - x0 < 1.0 and y1 - y0 > 3):
            return True
    if pair == {"brace", "line"} or pair == {"brackettip", "line"} or pair == {"brackettip", "fill"} or pair == {"fill", "line"} and False:
        return True
    if pair <= {"dyn"} or pair <= {"text"} or pair <= {"edigit"} or pair == {"text", "edigit"}:
        # Letters of one word or one dynamic
        if a.span == b.span or (a.baseline is not None and a.baseline == b.baseline and a.font == b.font):
            return True
        if pair <= {"dyn"} and a.baseline == b.baseline:
            return True
    if pair <= {"trillline"}:
        return True
    if pair == {"timesig"} or pair == {"edigit"} and a.baseline is not None and abs(a.bounds[0] - b.bounds[0]) < 0.5:
        return True  # stacked time signature digits
    if pair == {"line"}:
        # Segments of one polyline, as a bracket and its hook, or a hairpin's lines meeting
        p = inter.centroid
        for o in (a, b):
            x0, y0, x1, y1 = o.bounds
        return inter.area < 0.05 and (
            min(abs(p.x - a.bounds[0]), abs(p.x - a.bounds[2])) < 0.6
            and min(abs(p.x - b.bounds[0]), abs(p.x - b.bounds[2])) < 0.6
        )
    if pair == {"fill", "line"} or pair == {"fill"}:
        return False
    if pair == {"rest"}:
        return all(abs(p - q) < 0.05 for p, q in zip(a.bounds, b.bounds))
    return False


def links_index(page):
    out = []
    for l in page.get_links():
        loc = norm_uri(l.get("uri"))
        if loc:
            r = l["from"]
            out.append((r.x0, r.y0, r.x1, r.y1, loc))
    return out


def assign_locs(objs, links):
    tree_rects = [box(*l[:4]) for l in links]
    if not tree_rects:
        return
    tree = shapely.STRtree(tree_rects)
    for o in objs:
        x0, y0, x1, y1 = o.bounds
        cand = tree.query(box(x0 + 0.01, y0 + 0.01, x1 - 0.01, y1 - 0.01) if x1 - x0 > 0.03 and y1 - y0 > 0.03 else box(x0, y0, x1, y1))
        best = None
        for ci in cand:
            l = links[ci]
            if l[0] - 0.05 <= x0 and l[1] - 0.05 <= y0 and l[2] + 0.05 >= x1 and l[3] + 0.05 >= y1:
                area = (l[2] - l[0]) * (l[3] - l[1])
                if best is None or area < best[0]:
                    best = (area, l[4])
        if best:
            o.loc = best[1]


def measure_pdf(path, outdir, label):
    doc = pymupdf.open(path)
    fonts = Fonts(doc)
    rows_c, rows_s, rows_g, rows_e, rows_o = [], [], [], [], []
    for pno in range(len(doc)):
        page = doc[pno]
        W, H = page.rect.width, page.rect.height
        objs, whites, ss_page = page_objects(page, fonts)
        links = links_index(page)
        assign_locs(objs, links)
        staves = find_staves(objs)
        counts = defaultdict(int)
        for o in objs:
            counts[o.cls] += 1
        rows_o.append((label, pno + 1, " ".join(f"{k}={v}" for k, v in sorted(counts.items()))))
        # Edges: ink past the paper
        for o in objs:
            x0, y0, x1, y1 = o.bounds
            if x0 < 0 or y0 < 0 or x1 > W or y1 > H:
                rows_e.append((label, pno + 1, o.cls, o.name or "", f"{x0:.2f}", f"{y0:.2f}", f"{x1:.2f}", f"{y1:.2f}", o.loc or ""))
        # Staves and systems
        verticals = [o for o in objs if o.cls in ("barline", "line", "stem", "fill") and (o.bounds[3] - o.bounds[1]) > 2 * (ss_page or 4) and (o.bounds[2] - o.bounds[0]) < 3]
        braces = [o for o in objs if o.cls in ("brace", "brackettip")]
        systems = []
        for st in staves:
            if systems:
                prev = systems[-1][-1]
                if abs(prev["x0"] - st["x0"]) < 1 and any(
                    v.bounds[1] <= prev["bot"] + 0.5 and v.bounds[3] >= st["top"] - 0.5 and v.bounds[0] >= st["x0"] - 15 and v.bounds[2] <= st["x1"] + 1
                    for v in verticals
                ):
                    systems[-1].append(st)
                    continue
            systems.append([st])
        for si, sysm in enumerate(systems):
            for k, st in enumerate(sysm):
                rows_s.append((label, pno + 1, si + 1, k + 1, f"{st['x0']:.2f}", f"{st['x1']:.2f}", f"{st['top']:.2f}", f"{st['bot']:.2f}", f"{st['ss']:.4f}"))
            for k in range(len(sysm) - 1):
                g = (sysm[k + 1]["top"] - sysm[k]["bot"]) / sysm[k]["ss"]
                rows_g.append((label, pno + 1, "staff", si + 1, k + 1, f"{g:.3f}"))
            if si + 1 < len(systems):
                g = (systems[si + 1][0]["top"] - sysm[-1]["bot"]) / sysm[-1]["ss"]
                rows_g.append((label, pno + 1, "system", si + 1, si + 2, f"{g:.3f}"))
        # Contacts
        heads = [o for o in objs if o.cls == "head"]
        htree = shapely.STRtree([h.geom for h in heads]) if heads else None
        geoms = [o.geom for o in objs]
        tree = shapely.STRtree(geoms)
        wtree = shapely.STRtree([w[0] for w in whites]) if whites else None
        ia, ib = tree.query(geoms, predicate="intersects")
        for i, j in zip(ia, ib):
            if i >= j:
                continue
            a, b = objs[i], objs[j]
            if by_design(a, b, staves):
                continue
            inter = a.geom.intersection(b.geom)
            area = inter.area
            c = inter.centroid if not inter.is_empty else a.geom.centroid
            cx, cy = c.x, c.y
            # Whiteout drawn between the two objects over the whole contact
            hidden = ""
            vis_area = area
            if wtree is not None:
                lower, upper = (a, b) if a.seq < b.seq else (b, a)
                region = inter.buffer(2.0) if not inter.is_empty else lower.geom
                ws = [whites[k][0] for k in wtree.query(region) if lower.seq < whites[k][1] < upper.seq]
                if ws:
                    cover = unary_union(ws)
                    vis = lower.geom.difference(cover)
                    if not vis.intersects(upper.geom):
                        hidden = "hidden"
                        vis_area = 0.0
                    else:
                        vis_area = vis.intersection(upper.geom).area
                        hidden = "partly" if vis_area < area - 1e-6 else ""
            nh = ""
            if htree is not None:
                k = htree.query_nearest(Point(cx, cy))
                if len(k):
                    nh = heads[int(k[0])].loc or ""
            st = nearest_staff(staves, cx, cy)
            stx = staves.index(st) + 1 if st else 0
            rows_c.append((
                label, pno + 1, a.cls, a.name or "", a.loc or "", b.cls, b.name or "", b.loc or "",
                f"{area:.4f}", f"{vis_area:.4f}", hidden, f"{cx:.2f}", f"{cy:.2f}", nh, stx,
            ))
    return rows_c, rows_s, rows_g, rows_e, rows_o


def main():
    outdir = sys.argv[1]
    os.makedirs(outdir, exist_ok=True)
    allc, alls, allg, alle, allo = [], [], [], [], []
    for path in sys.argv[2:]:
        label = os.path.join(os.path.basename(os.path.dirname(path)), os.path.basename(path))
        try:
            c, s, g, e, o = measure_pdf(path, outdir, label)
        except Exception as ex:  # noqa: BLE001
            print(f"error {label}: {ex!r}", file=sys.stderr)
            raise
        allc += c
        alls += s
        allg += g
        alle += e
        allo += o
        print(f"{label}: {len(c)} contacts", file=sys.stderr)

    def write(name, header, rows):
        with open(os.path.join(outdir, name), "w") as f:
            f.write("\t".join(header) + "\n")
            for r in rows:
                f.write("\t".join(str(v) for v in r) + "\n")

    write("contacts.tsv", ["pdf", "page", "acls", "aname", "aloc", "bcls", "bname", "bloc", "area", "visarea", "hidden", "x", "y", "nearhead", "staff"], allc)
    write("staves.tsv", ["pdf", "page", "system", "staff", "x0", "x1", "top", "bot", "ss"], alls)
    write("gaps.tsv", ["pdf", "page", "kind", "from", "to", "gap_ss"], allg)
    write("edges.tsv", ["pdf", "page", "cls", "name", "x0", "y0", "x1", "y1", "loc"], alle)
    write("objects.tsv", ["pdf", "page", "counts"], allo)


if __name__ == "__main__":
    main()
