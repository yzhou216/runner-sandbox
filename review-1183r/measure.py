# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Ink geometry of a LilyPond PDF: contacts, staff gaps, and overruns.

Usage: python3 measure.py PDF OUT.json.gz [SOURCEROOT]

Every drawn object of each page becomes a shape in PDF points: a glyph
from its outline in the embedded font program (CFF or TrueType), placed
by the text matrix, and a path from its segments, filled by its fill rule
and stroked by its width, caps, and joins.  Curves are flattened with a
tolerance of 0.01 pt to find pairs closer than 0.05 pt, and those pairs
are measured again with curves flattened to 1e-5 pt.  A pair at distance
0 (shared area or touching outlines) is a contact; a pair closer than
0.01 pt but not touching is a near miss, measured a third time with
curves flattened to 1e-7 pt and, for stroked curves, by the distance to
the curve itself refined by Newton steps.  White ink is left out, so ink
under a whiteout counts.

Staff lines are the horizontal strokes or thin boxes that come in groups
of equally spaced lines with the same ends.  The point-and-click links of
the PDF give the source location of each object that LilyPond made from
an event; a drawn object takes the link whose rectangle contains its
bounding box most tightly.
"""

import gzip
import io
import json
import math
import re
import sys
from collections import defaultdict

import pymupdf as fitz
import numpy as np
import shapely
from fontTools.cffLib import CFFFontSet
from fontTools.pens.basePen import BasePen
from fontTools.ttLib import TTFont
from shapely.geometry import LineString, MultiLineString, Polygon, box
from shapely.ops import nearest_points, polygonize, unary_union

COARSE = 0.01
FINE = 1e-5
FINEST = 1e-7
NEAR = 0.01
MARGIN = 0.05


# Flattening ---------------------------------------------------------------

def flatten_cubic(p0, c1, c2, p3, tol):
    p0, c1, c2, p3 = (np.asarray(p, dtype=float) for p in (p0, c1, c2, p3))
    m = max(np.linalg.norm(p0 - 2 * c1 + c2), np.linalg.norm(c1 - 2 * c2 + p3))
    n = max(1, int(math.ceil(math.sqrt(6 * m / (8 * tol))))) if m > 0 else 1
    n = min(n, 200000)
    t = np.linspace(0, 1, n + 1)[1:, None]
    u = 1 - t
    pts = u ** 3 * p0 + 3 * u * u * t * c1 + 3 * u * t * t * c2 + t ** 3 * p3
    return [tuple(p) for p in pts]


def flatten_quad(p0, c, p2, tol):
    p0, c, p2 = (np.asarray(p, dtype=float) for p in (p0, c, p2))
    m = np.linalg.norm(p0 - 2 * c + p2)
    n = max(1, int(math.ceil(math.sqrt(2 * m / (8 * tol))))) if m > 0 else 1
    n = min(n, 200000)
    t = np.linspace(0, 1, n + 1)[1:, None]
    u = 1 - t
    pts = u * u * p0 + 2 * u * t * c + t * t * p2
    return [tuple(p) for p in pts]


def flatten_subpath(segs, tol):
    """Points of a subpath: segments ('l', a, b) and ('c', a, c1, c2, b)."""
    pts = [tuple(segs[0][1])]
    for s in segs:
        if s[0] == "l":
            pts.append(tuple(s[2]))
        elif s[0] == "c":
            pts.extend(flatten_cubic(s[1], s[2], s[3], s[4], tol))
        elif s[0] == "q":
            pts.extend(flatten_quad(s[1], s[2], s[3], tol))
    return pts


def ring_area(pts):
    a = 0.0
    for (x0, y0), (x1, y1) in zip(pts, pts[1:] + pts[:1]):
        a += x0 * y1 - x1 * y0
    return a / 2


def fill_shape(subpaths, even_odd, tol):
    rings = []
    for sp in subpaths:
        pts = flatten_subpath(sp, tol)
        if len(pts) >= 3:
            if pts[0] != pts[-1]:
                pts = pts + [pts[0]]
            if abs(ring_area(pts[:-1])) > 1e-12:
                rings.append(pts)
    if not rings:
        return None
    if len(rings) == 1:
        p = Polygon(rings[0])
        if not p.is_valid:
            p = shapely.make_valid(p)
        return p
    lines = unary_union([LineString(r) for r in rings])
    faces = list(polygonize(lines))
    signs = [1 if ring_area(r[:-1]) > 0 else -1 for r in rings]
    rpolys = [shapely.make_valid(Polygon(r)) for r in rings]
    keep = []
    for f in faces:
        pt = f.representative_point()
        w = 0
        c = 0
        for s, rp in zip(signs, rpolys):
            if rp.contains(pt):
                w += s
                c += 1
        if (c % 2 == 1) if even_odd else (w != 0):
            keep.append(f)
    if not keep:
        return None
    return unary_union(keep)


# Fonts ----------------------------------------------------------------------

class SegPen(BasePen):
    def __init__(self):
        super().__init__(None)
        self.subpaths = []
        self.cur = None
        self.start = None

    def _moveTo(self, p):
        self.cur = []
        self.subpaths.append(self.cur)
        self.start = p
        self.last = p

    def _lineTo(self, p):
        self.cur.append(("l", self.last, p))
        self.last = p

    def _curveToOne(self, c1, c2, p):
        self.cur.append(("c", self.last, c1, c2, p))
        self.last = p

    def _qCurveToOne(self, c, p):
        self.cur.append(("q", self.last, c, p))
        self.last = p

    def _closePath(self):
        if self.cur is not None and self.last != self.start:
            self.cur.append(("l", self.last, self.start))
        self.cur = None

    def _endPath(self):
        self.cur = None


class FontProgram:
    def __init__(self, buf, ext):
        self.ok = False
        self.cache = {}
        self.matrix = (0.001, 0, 0, 0.001, 0, 0)
        try:
            if ext in ("cff",):
                cff = CFFFontSet()
                cff.decompile(io.BytesIO(buf), None)
                self.font = cff[cff.fontNames[0]]
                self.charset = self.font.charset
                self.cs = self.font.CharStrings
                fm = getattr(self.font, "FontMatrix", None)
                if fm:
                    self.matrix = tuple(fm)
                self.kind = "cff"
                self.ok = True
            elif ext in ("ttf", "otf"):
                self.tt = TTFont(io.BytesIO(buf))
                self.glyphset = self.tt.getGlyphSet()
                self.order = self.tt.getGlyphOrder()
                upm = self.tt["head"].unitsPerEm
                self.matrix = (1 / upm, 0, 0, 1 / upm, 0, 0)
                self.kind = "tt"
                self.ok = True
        except Exception as e:  # noqa: BLE001
            self.error = repr(e)

    def glyph(self, gid):
        if gid in self.cache:
            return self.cache[gid]
        name = None
        subpaths = []
        try:
            if self.kind == "cff":
                name = self.charset[gid]
                pen = SegPen()
                self.cs[name].draw(pen)
                subpaths = [s for s in pen.subpaths if s]
            else:
                name = self.order[gid]
                pen = SegPen()
                self.glyphset[name].draw(pen)
                subpaths = [s for s in pen.subpaths if s]
        except Exception:  # noqa: BLE001
            pass
        self.cache[gid] = (name, subpaths)
        return self.cache[gid]


# Elements -------------------------------------------------------------------

class El:
    __slots__ = ("i", "kind", "name", "cls", "sub", "subpaths", "fill", "even_odd", "sw", "cap",
                 "join", "bbox", "link", "seq", "color", "font", "text", "obj", "staff", "geo",
                 "extra", "closed")

    def __init__(self, **kw):
        for k in self.__slots__:
            setattr(self, k, kw.get(k))
        if self.extra is None:
            self.extra = {}
        self.geo = {}

    def segs_bbox(self):
        xs = []
        ys = []
        for sp in self.subpaths:
            for s in sp:
                for p in s[1:]:
                    xs.append(p[0])
                    ys.append(p[1])
        hw = (self.sw or 0) / 2
        return (min(xs) - hw, min(ys) - hw, max(xs) + hw, max(ys) + hw)

    def shapes(self, tol):
        """(polygon or None, centerline or None, half width) at tolerance."""
        if tol in self.geo:
            return self.geo[tol]
        poly = None
        line = None
        hw = 0.0
        if self.fill:
            poly = fill_shape(self.subpaths, self.even_odd, tol)
        if self.sw:
            hw = self.sw / 2
            lines = []
            for sp in self.subpaths:
                pts = flatten_subpath(sp, tol)
                if self.closed and pts[0] != pts[-1]:
                    pts = pts + [pts[0]]
                if len(pts) >= 2:
                    lines.append(pts)
            if lines:
                line = MultiLineString(lines) if len(lines) > 1 else LineString(lines[0])
                if self.cap != 1 or self.join != 1:
                    # Butt or square caps, or miter joins: an exact polygon
                    cap = {0: "flat", 1: "round", 2: "square"}.get(self.cap, "flat")
                    join = {0: "mitre", 1: "round", 2: "bevel"}.get(self.join, "mitre")
                    sp_poly = line.buffer(hw, cap_style=cap, join_style=join, mitre_limit=10,
                                          quad_segs=max(8, int(math.pi * hw / max(tol, 1e-9) ** 0.5)))
                    poly = sp_poly if poly is None else unary_union([poly, sp_poly])
                    line = None
                    hw = 0.0
        self.geo[tol] = (poly, line, hw)
        return self.geo[tol]



def shape_bbox(el):
    poly, line, hw = el.shapes(COARSE)
    bs = []
    if poly is not None and not poly.is_empty:
        bs.append(poly.bounds)
    if line is not None and not line.is_empty:
        b = line.bounds
        bs.append((b[0] - hw, b[1] - hw, b[2] + hw, b[3] + hw))
    if not bs:
        return el.segs_bbox()
    return (min(b[0] for b in bs), min(b[1] for b in bs), max(b[2] for b in bs), max(b[3] for b in bs))


def dist(a, b, tol):
    pa, la, ha = a.shapes(tol)
    pb, lb, hb = b.shapes(tol)
    best = math.inf
    if pa is not None and pb is not None:
        best = min(best, pa.distance(pb))
    if pa is not None and lb is not None:
        best = min(best, pa.distance(lb) - hb)
    if la is not None and pb is not None:
        best = min(best, la.distance(pb) - ha)
    if la is not None and lb is not None:
        best = min(best, la.distance(lb) - ha - hb)
    return best


def contact_point(a, b, tol):
    pa, la, _ = a.shapes(tol)
    pb, lb, _ = b.shapes(tol)
    ga = pa if pa is not None else la
    gb = pb if pb is not None else lb
    if pa is not None and la is not None:
        ga = unary_union([pa, la])
    if pb is not None and lb is not None:
        gb = unary_union([pb, lb])
    try:
        inter = None
        if pa is not None and pb is not None and pa.intersects(pb):
            inter = pa.intersection(pb)
        if inter is not None and not inter.is_empty:
            c = inter.representative_point()
            return (c.x, c.y), inter.area
        p1, p2 = nearest_points(ga, gb)
        return ((p1.x + p2.x) / 2, (p1.y + p2.y) / 2), 0.0
    except Exception:  # noqa: BLE001
        return (None, None), 0.0


def overlap_area(a, b, tol):
    pa, _, _ = a.shapes(tol)
    pb, _, _ = b.shapes(tol)
    if pa is None or pb is None:
        return 0.0
    try:
        return pa.intersection(pb).area
    except Exception:  # noqa: BLE001
        return 0.0


def bezier_refine(a, b):
    """Distance by the curves themselves for elements made of stroked or
    filled cubic segments: start from the closest flattened points and
    refine each curve parameter by Newton steps on the squared distance."""
    segs = []
    for el in (a, b):
        lst = []
        for sp in el.subpaths:
            for s in sp:
                lst.append(s)
        segs.append(lst)

    def ev(s, t):
        if s[0] == "l":
            p0, p1 = np.array(s[1]), np.array(s[2])
            return p0 + (p1 - p0) * t, p1 - p0, np.zeros(2)
        if s[0] == "c":
            p0, c1, c2, p3 = (np.array(p) for p in s[1:])
            u = 1 - t
            pt = u ** 3 * p0 + 3 * u * u * t * c1 + 3 * u * t * t * c2 + t ** 3 * p3
            d1 = 3 * u * u * (c1 - p0) + 6 * u * t * (c2 - c1) + 3 * t * t * (p3 - c2)
            d2 = 6 * u * (c2 - 2 * c1 + p0) + 6 * t * (p3 - 2 * c2 + c1)
            return pt, d1, d2
        p0, c, p2 = (np.array(p) for p in s[1:])
        u = 1 - t
        return u * u * p0 + 2 * u * t * c + t * t * p2, 2 * u * (c - p0) + 2 * t * (p2 - c), 2 * (p2 - 2 * c + p0)

    best = math.inf
    for sa in segs[0]:
        for sb in segs[1]:
            ta = np.linspace(0, 1, 65)
            tb = np.linspace(0, 1, 65)
            pa = np.array([ev(sa, t)[0] for t in ta])
            pb = np.array([ev(sb, t)[0] for t in tb])
            d = np.linalg.norm(pa[:, None, :] - pb[None, :, :], axis=2)
            i, j = np.unravel_index(np.argmin(d), d.shape)
            if d[i, j] > 1.0:
                continue
            s, t = ta[i], tb[j]
            for _ in range(60):
                A, A1, A2 = ev(sa, s)
                B, B1, B2 = ev(sb, t)
                r = A - B
                g = np.array([r @ A1, -(r @ B1)])
                H = np.array([[A1 @ A1 + r @ A2, -(A1 @ B1)], [-(A1 @ B1), B1 @ B1 - r @ B2]])
                try:
                    step = np.linalg.solve(H, g)
                except np.linalg.LinAlgError:
                    break
                s = min(1.0, max(0.0, s - step[0]))
                t = min(1.0, max(0.0, t - step[1]))
                if np.abs(step).max() < 1e-14:
                    break
            A = ev(sa, s)[0]
            B = ev(sb, t)[0]
            best = min(best, float(np.linalg.norm(A - B)))
    ha = (a.sw or 0) / 2
    hb = (b.sw or 0) / 2
    return best - ha - hb


# Extraction -----------------------------------------------------------------

LINK_RE = re.compile(r"^textedit://(.*):(\d+):(\d+):(\d+)$")


def is_white(c):
    return c is not None and len(c) >= 3 and all(v > 0.999 for v in c[:3])


def drawing_subpaths(d):
    subpaths = []
    cur = None
    last = None
    for it in d["items"]:
        op = it[0]
        if op == "l":
            a, b = (it[1].x, it[1].y), (it[2].x, it[2].y)
            if cur is None or last is None or abs(a[0] - last[0]) > 1e-9 or abs(a[1] - last[1]) > 1e-9:
                cur = []
                subpaths.append(cur)
            cur.append(("l", a, b))
            last = b
        elif op == "c":
            pts = [(p.x, p.y) for p in it[1:5]]
            a = pts[0]
            if cur is None or last is None or abs(a[0] - last[0]) > 1e-9 or abs(a[1] - last[1]) > 1e-9:
                cur = []
                subpaths.append(cur)
            cur.append(("c", *pts))
            last = pts[3]
        elif op == "re":
            r = it[1]
            pts = [(r.x0, r.y0), (r.x1, r.y0), (r.x1, r.y1), (r.x0, r.y1)]
            subpaths.append([("l", pts[k], pts[(k + 1) % 4]) for k in range(4)])
            cur = None
            last = None
        elif op == "qu":
            q = it[1]
            pts = [(q.ul.x, q.ul.y), (q.ur.x, q.ur.y), (q.lr.x, q.lr.y), (q.ll.x, q.ll.y)]
            subpaths.append([("l", pts[k], pts[(k + 1) % 4]) for k in range(4)])
            cur = None
            last = None
    return subpaths


def same_items(a, b):
    ia, ib = a["items"], b["items"]
    if len(ia) != len(ib):
        return False
    for x, y in zip(ia, ib):
        if x[0] != y[0]:
            return False
        if x[0] == "re":
            ra, rb = x[1], y[1]
            if max(abs(ra.x0 - rb.x0), abs(ra.y0 - rb.y0), abs(ra.x1 - rb.x1), abs(ra.y1 - rb.y1)) > 2e-3:
                return False
        else:
            for p, q in zip(x[1:], y[1:]):
                if hasattr(p, "x") and (abs(p.x - q.x) > 2e-3 or abs(p.y - q.y) > 2e-3):
                    return False
    return True


def extract(page, fonts):
    els = []
    raw = page.get_drawings()
    merged = []
    k = 0
    while k < len(raw):
        d = raw[k]
        if k + 1 < len(raw):
            e = raw[k + 1]
            if {d["type"], e["type"]} == {"f", "s"} and same_items(d, e):
                f_, s_ = (d, e) if d["type"] == "f" else (e, d)
                m = dict(s_)
                m["type"] = "fs"
                m["fill"] = f_.get("fill")
                m["fill_opacity"] = f_.get("fill_opacity")
                m["even_odd"] = f_.get("even_odd")
                m["fill_items"] = f_["items"]
                merged.append(m)
                k += 2
                continue
        merged.append(d)
        k += 1
    for d in merged:
        typ = d.get("type")
        fill = typ in ("f", "fs")
        stroke = typ in ("s", "fs")
        fc = d.get("fill")
        sc = d.get("color")
        if fill and (is_white(fc) or (d.get("fill_opacity") is not None and d.get("fill_opacity") == 0)):
            fill = False
        if stroke and (is_white(sc) or (d.get("stroke_opacity") is not None and d.get("stroke_opacity") == 0)):
            stroke = False
        if not fill and not stroke:
            if (typ in ("f", "fs") and is_white(fc)) or (typ == "s" and is_white(sc)):
                r = d["rect"]
                els.append(El(kind="white", subpaths=drawing_subpaths(d), fill=True, even_odd=False, sw=0,
                              bbox=(r.x0, r.y0, r.x1, r.y1), seq=d.get("seqno"), color=fc or sc))
            continue
        sp = drawing_subpaths(d)
        if not sp:
            continue
        caps = d.get("lineCap") or (0, 0, 0)
        cap = caps[0] if isinstance(caps, (tuple, list)) else caps
        join = d.get("lineJoin")
        join = int(round(join)) if join is not None else 0
        el = El(kind="path", subpaths=sp, fill=fill, even_odd=bool(d.get("even_odd")),
                sw=(d.get("width") or 0) if stroke else 0, cap=cap, join=join,
                closed=bool(d.get("closePath")), seq=d.get("seqno"), color=fc if fill else sc,
                extra={"dashes": d.get("dashes"), "type": typ})
        el.bbox = shape_bbox(el)
        els.append(el)
    for si, span in enumerate(page.get_texttrace()):
        if span.get("type") == 3:
            continue
        color = span.get("color")
        if is_white(color) or span.get("opacity", 1) == 0:
            continue
        fname = span.get("font")
        prog = fonts.get(fname)
        size = span["size"]
        dx, dy = span.get("dir", (1, 0))
        for ci, ch in enumerate(span["chars"]):
            uni, gid, origin, cbbox = ch[0], ch[1], ch[2], ch[3]
            name, gsub = (None, [])
            if prog is not None and prog.ok:
                name, gsub = prog.glyph(gid)
            if not gsub:
                continue
            a, b, c, d_, e, f = prog.matrix
            ox, oy = origin

            def tr(p):
                gx = (a * p[0] + c * p[1] + e) * size
                gy = (b * p[0] + d_ * p[1] + f) * size
                # Glyph space y up; page y down; rotate by the writing direction
                return (ox + gx * dx + gy * dy, oy + gx * dy - gy * dx)

            sub = []
            for spth in gsub:
                sub.append([(s[0], *[tr(p) for p in s[1:]]) for s in spth])
            el = El(kind="glyph", subpaths=sub, fill=True, even_odd=False, sw=0, seq=span.get("seqno"),
                    color=color, font=fname, name=name, text=chr(uni) if isinstance(uni, int) else uni,
                    extra={"span": si, "ci": ci, "size": size, "origin": (ox, oy)})
            el.bbox = shape_bbox(el)
            els.append(el)
    for i, e in enumerate(els):
        e.i = i
    return els


def load_fonts(doc, page):
    fonts = {}
    for f in page.get_fonts(full=True):
        xref, ext, ftype, basefont, name = f[0], f[1], f[2], f[3], f[4]
        try:
            info = doc.extract_font(xref)
        except Exception:  # noqa: BLE001
            continue
        buf = info[3] if len(info) > 3 else None
        if not buf:
            continue
        prog = FontProgram(buf, info[1])
        base = basefont.split("+", 1)[-1]
        for key in (basefont, base, name):
            fonts.setdefault(key, prog)
    return fonts


# Staves ---------------------------------------------------------------------

def horizontal_line(e):
    """(y, x0, x1, thickness) of a horizontal stroke or thin box, else None."""
    if e.kind != "path" or len(e.subpaths) != 1:
        return None
    sp = e.subpaths[0]
    pts = [s[1] for s in sp] + [sp[-1][-1]]
    if any(s[0] != "l" for s in sp):
        return None
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    if e.sw and not e.fill and len(sp) == 1:
        if abs(ys[0] - ys[1]) < 1e-3:
            return ((ys[0] + ys[1]) / 2, min(xs), max(xs), e.sw, e.cap)
        return None
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    if e.fill and (x1 - x0) > 3 * (y1 - y0) and len(set(round(y, 3) for y in ys)) <= 2:
        return ((y0 + y1) / 2, x0 - (e.sw or 0) / 2, x1 + (e.sw or 0) / 2, (y1 - y0) + (e.sw or 0), e.cap)
    return None


def find_staves(els):
    cand = []
    for e in els:
        h = horizontal_line(e)
        if h and h[2] - h[1] > 20 and e.sw and not e.fill:
            cand.append((e, h))
    groups = defaultdict(list)
    for e, h in cand:
        groups[(round(h[1], 1), round(h[2], 1))].append((e, h))
    staves = []
    for key, lst in groups.items():
        lst.sort(key=lambda t: t[1][0])
        i = 0
        while i < len(lst):
            run = [lst[i]]
            j = i + 1
            while j < len(lst):
                gap = lst[j][1][0] - run[-1][1][0]
                if len(run) == 1:
                    if gap < 12:
                        run.append(lst[j])
                        j += 1
                        continue
                    break
                sp = run[1][1][0] - run[0][1][0]
                if abs(gap - sp) < 0.02 and len(run) < 5:
                    run.append(lst[j])
                    j += 1
                    continue
                break
            if len(run) >= 3:
                ys = [r[1][0] for r in run]
                sps = [b - a for a, b in zip(ys, ys[1:])]
                staves.append({"lines": run, "ys": ys, "ss": sum(sps) / len(sps), "x0": run[0][1][1],
                               "x1": run[0][1][2], "th": run[0][1][3], "cap": run[0][1][4]})
                i = j
            else:
                i += 1
    staves.sort(key=lambda s: (s["ys"][0], s["x0"]))
    for k, s in enumerate(staves):
        for li, (e, _) in enumerate(s["lines"]):
            e.cls = "staffline"
            e.staff = k
            e.extra["line"] = li
            e.extra["nlines"] = len(s["lines"])
        s["id"] = k
    return staves


# Classification ------------------------------------------------------------

def glyph_class(name, font):
    if name is None:
        return "glyph"
    f = (font or "").lower()
    if "emmentaler" in f or "feta" in f:
        if "brace" in f:
            return "brace"
        for pre, cls in (("noteheads.", "notehead"), ("accidentals.", "accidental"), ("flags.", "flag"),
                         ("rests.", "rest"), ("dots.", "dot"), ("clefs.", "clef"), ("timesig.", "timesig"),
                         ("brackettips.", "brackettip"), ("ties.", "lyrictie"), ("pedal.", "pedal"),
                         ("arrowheads.", "arrowhead"), ("custodes.", "custos")):
            if name.startswith(pre):
                return cls
        if name.startswith("scripts."):
            s = name[8:]
            if "staccatissimo" in s:
                return "staccatissimo"
            if s == "staccato":
                return "staccato"
            if s == "trill":
                return "trill"
            if s.startswith("trill_element") or s.startswith("trilelement"):
                return "trillspan"
            if s.startswith("arpeggio"):
                return "arpeggio"
            return "script"
        if name in ("zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine",
                    "plus", "comma", "hyphen", "period", "space"):
            return "fetanumber"
        if name in ("f", "m", "p", "r", "s", "z", "n"):
            return "dynamic"
        return "fetaglyph"
    return "text"


def vertical_line(e):
    """(x, y0, y1, thickness, is_box) of a vertical stroke or thin box."""
    if e.kind != "path" or len(e.subpaths) != 1:
        return None
    sp = e.subpaths[0]
    if any(s_[0] != "l" for s_ in sp):
        return None
    pts = [s_[1] for s_ in sp] + [sp[-1][-1]]
    xs = [p_[0] for p_ in pts]
    ys = [p_[1] for p_ in pts]
    if e.sw and not e.fill and len(sp) == 1:
        if abs(xs[0] - xs[1]) < 1e-3:
            return ((xs[0] + xs[1]) / 2, min(ys), max(ys), e.sw, False)
        return None
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    if e.fill and (y1 - y0) > 3 * (x1 - x0) and len(set(round(x, 3) for x in xs)) <= 2:
        return ((x0 + x1) / 2, y0 - (e.sw or 0) / 2, y1 + (e.sw or 0) / 2, (x1 - x0) + (e.sw or 0), True)
    return None


def classify_paths(els, staves, ss_default):
    heads = [e for e in els if e.cls == "notehead"]
    for e in els:
        if e.kind != "path" or e.cls:
            continue
        x0, y0, x1, y1 = e.bbox
        w, h = x1 - x0, y1 - y0
        has_curve = any(s_[0] == "c" for sp in e.subpaths for s_ in sp)
        st = nearest_staff(staves, (y0 + y1) / 2)
        ss = st["ss"] if st else ss_default
        hl = horizontal_line(e)
        vl = vertical_line(e)
        if has_curve:
            e.cls = "curve"
        elif hl is not None:
            y = hl[0]
            near_ledger = False
            if st is not None:
                top, bot = st["ys"][0], st["ys"][-1]
                for base, sign in ((top, -1), (bot, 1)):
                    k = (y - base) / ss * sign
                    if k > 0.5 and abs(k - round(k)) < 0.08 and round(k) >= 1:
                        near_ledger = True
            if near_ledger and (hl[2] - hl[1]) < 4.5 * ss and hl[3] < 0.5 * ss and hl[3] > 0.15 * ss:
                e.cls = "ledger"
            elif hl[3] >= 0.3 * ss:
                e.cls = "hbox"
            else:
                e.cls = "hline"
        elif vl is not None:
            e.cls = "vbox" if vl[4] else "vstroke"
            e.extra["vl"] = vl
        elif len(e.subpaths) == 1 and len(e.subpaths[0]) == 4 and e.fill:
            pts = [s_[1] for s_ in e.subpaths[0]]
            xs = sorted(p_[0] for p_ in pts)
            if abs(xs[0] - xs[1]) < 0.01 and abs(xs[2] - xs[3]) < 0.01 and w > h * 0.2:
                e.cls = "beam"
            else:
                e.cls = "polygon"
        elif e.sw and not e.fill:
            e.cls = "stroke"
        else:
            e.cls = "path"
    # Stems: vertical boxes that touch a note head at one end; bar lines:
    # vertical strokes and the other tall vertical boxes
    for e in els:
        if e.cls not in ("vbox", "vstroke"):
            continue
        x, y0, y1, th, isbox = e.extra["vl"]
        st = nearest_staff(staves, (y0 + y1) / 2)
        ss = st["ss"] if st else ss_default
        if isbox:
            for hd in heads:
                hx0, hy0, hx1, hy1 = hd.bbox
                if hy1 < y0 - 0.3 or hy0 > y1 + 0.3:
                    continue
                if min(abs(x - hx0), abs(x - hx1)) < 0.3 * ss:
                    hcy = (hy0 + hy1) / 2
                    if abs(hcy - y0) < 0.8 * ss or abs(hcy - y1) < 0.8 * ss:
                        e.cls = "stem"
                        break
            if e.cls == "vbox" and (y1 - y0) > 2.5 * ss:
                e.cls = "barline"
        else:
            if (y1 - y0) > 2.5 * ss:
                e.cls = "barline"
    stems = [e for e in els if e.cls == "stem"]
    for e in els:
        if e.cls != "hbox":
            continue
        x0, y0, x1, y1 = e.bbox
        for st_ in stems:
            sx0, sy0, sx1, sy1 = st_.bbox
            if sx0 <= x1 + 0.05 and sx1 >= x0 - 0.05 and sy0 <= y1 + 0.05 and sy1 >= y0 - 0.05:
                e.cls = "beam"
                break


def nearest_staff(staves, y):
    best = None
    bd = math.inf
    for s in staves:
        top, bot = s["ys"][0], s["ys"][-1]
        d = 0 if top <= y <= bot else min(abs(y - top), abs(y - bot))
        if d < bd:
            bd = d
            best = s
    return best


NO_LINK = {"staffline", "ledger", "barline", "brace", "brackettip", "accidental", "flag", "stem", "dot", "beam"}


def assign_links(els, links):
    """Link of each object: the rectangle that covers most of its bounding
    box, at least 60 %, the smallest of those within 5 % of the best."""
    if not links:
        return
    rects = np.array([l["rect"] for l in links])
    rarea = (rects[:, 2] - rects[:, 0]) * (rects[:, 3] - rects[:, 1])
    for e in els:
        if e.kind == "white" or e.cls in NO_LINK:
            continue
        x0, y0, x1, y1 = e.bbox
        ea = max((x1 - x0) * (y1 - y0), 1e-6)
        ix = np.clip(np.minimum(rects[:, 2], x1) - np.maximum(rects[:, 0], x0), 0, None)
        iy = np.clip(np.minimum(rects[:, 3], y1) - np.maximum(rects[:, 1], y0), 0, None)
        if (x1 - x0) < 1e-3 or (y1 - y0) < 1e-3:
            # Degenerate box: containment of its centre
            cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
            frac = ((rects[:, 0] <= cx + 0.3) & (rects[:, 2] >= cx - 0.3) & (rects[:, 1] <= cy + 0.3) & (rects[:, 3] >= cy - 0.3)).astype(float)
        else:
            frac = ix * iy / ea
        best = frac.max()
        if best < 0.6:
            continue
        idx = np.nonzero(frac >= best - 0.05)[0]
        e.link = int(idx[np.argmin(rarea[idx])])


def note_sources(ink, staves, ss_default, links):
    """Source of the note of each note head, stem, flag, accidental and
    dot: a head's own link; an accidental's head to its right at the
    height of its origin; a stem's head at one of its ends; a flag's head
    through the stem it hangs on; a dot's head to its left."""
    heads = [e for e in ink if e.cls == "notehead"]
    for h in heads:
        h.extra["nsrc"] = links[h.link]["src"] if h.link is not None else None
    stems = [e for e in ink if e.cls == "stem"]
    for st_ in stems:
        x, y0, y1, th, _ = st_.extra["vl"]
        best = None
        bd = math.inf
        for h in heads:
            if h.bbox[1] > y1 + 1 or h.bbox[3] < y0 - 1:
                continue
            dx = min(abs(x - h.bbox[0]), abs(x - h.bbox[2]))
            if dx > 1.0:
                continue
            hy = (h.bbox[1] + h.bbox[3]) / 2
            dy = min(abs(hy - y0), abs(hy - y1))
            if dy + dx < bd:
                bd = dy + dx
                best = h
        st_.extra["head"] = best
        st_.extra["nsrc"] = best.extra.get("nsrc") if best else None
    for e in ink:
        if e.cls == "accidental":
            ox, oy = e.extra.get("origin", ((e.bbox[0] + e.bbox[2]) / 2, (e.bbox[1] + e.bbox[3]) / 2))
            st = nearest_staff(staves, oy)
            ss = st["ss"] if st else ss_default
            best = None
            bd = math.inf
            for h in heads:
                hy = (h.bbox[1] + h.bbox[3]) / 2
                if abs(hy - oy) > 0.35 * ss:
                    continue
                dx = h.bbox[0] - e.bbox[2]
                if dx < -1.0 or dx > 12 * ss:
                    continue
                if dx < bd:
                    bd = dx
                    best = h
            e.extra["nsrc"] = best.extra.get("nsrc") if best else None
        elif e.cls == "flag":
            best = None
            bd = math.inf
            for st_ in stems:
                x, y0, y1, th, _ = st_.extra["vl"]
                if e.bbox[1] > y1 + 0.5 or e.bbox[3] < y0 - 0.5:
                    continue
                dx = abs(e.bbox[0] - x)
                if dx < bd:
                    bd = dx
                    best = st_
            if best is not None and bd < 1.5:
                e.extra["nsrc"] = best.extra.get("nsrc")
                e.extra["stem_seq"] = best.seq
        elif e.cls == "dot":
            cy = (e.bbox[1] + e.bbox[3]) / 2
            st = nearest_staff(staves, cy)
            ss = st["ss"] if st else ss_default
            best = None
            bd = math.inf
            for h in heads:
                hy = (h.bbox[1] + h.bbox[3]) / 2
                if abs(hy - cy) > 0.8 * ss:
                    continue
                dx = e.bbox[0] - h.bbox[2]
                if dx < -0.5 or dx > 6 * ss:
                    continue
                if dx < bd:
                    bd = dx
                    best = h
            e.extra["nsrc"] = best.extra.get("nsrc") if best else None


# Main -----------------------------------------------------------------------

def page_report(doc, pno):
    page = doc[pno]
    fonts = load_fonts(doc, page)
    els = extract(page, fonts)
    links = []
    for l in page.get_links():
        uri = l.get("uri") or ""
        m = LINK_RE.match(uri)
        if not m:
            continue
        r = l["from"]
        path = m.group(1)
        mm = re.search(r"/ly/[^/]+/(.*)$", path)
        rel = mm.group(1) if mm else path
        links.append({"rect": (r.x0, r.y0, r.x1, r.y1), "src": f"{rel}:{m.group(2)}:{m.group(3)}:{m.group(4)}"})
    ink = [e for e in els if e.kind != "white"]
    for e in ink:
        if e.kind == "glyph":
            e.cls = glyph_class(e.name, e.font)
    staves = find_staves(ink)
    ss_default = staves[0]["ss"] if staves else 5.0
    classify_paths(ink, staves, ss_default)
    assign_links(ink, links)
    for e in ink:
        st = nearest_staff(staves, (e.bbox[1] + e.bbox[3]) / 2)
        if e.staff is None and st is not None:
            e.staff = st["id"]
    note_sources(ink, staves, ss_default, links)
    # Objects: adjacent glyphs of one text run, and objects of one class
    # with the same link, such as the lines of a hairpin
    obj = 0
    for e in ink:
        e.obj = None
    glyphs = sorted([e for e in ink if e.kind == "glyph" and e.cls in ("text", "dynamic", "fetanumber", "trillspan", "fetaglyph")],
                    key=lambda e: (e.seq or 0, e.extra.get("ci", 0)))
    prev = None
    for e in glyphs:
        if (prev is not None and prev.extra.get("span") == e.extra.get("span") and prev.cls == e.cls
                and e.bbox[0] - prev.bbox[2] < 1.5 and e.bbox[0] >= prev.bbox[0] - 0.5):
            e.obj = prev.obj
        else:
            e.obj = obj
            obj += 1
        prev = e
    # Same link: one object (merging glyph runs and path pieces that share a
    # link), except note heads, which share links with nothing else
    first = {}
    for e in ink:
        if e.link is None or e.cls in ("notehead", "stem", "flag", "accidental", "dot", "beam"):
            continue
        key = e.link
        if key in first:
            o = first[key]
            if e.obj is None:
                e.obj = o
            elif e.obj != o:
                old = e.obj
                for f in ink:
                    if f.obj == old:
                        f.obj = o
        else:
            if e.obj is None:
                e.obj = obj
                obj += 1
            first[key] = e.obj
    for e in ink:
        if e.obj is None:
            e.obj = obj
            obj += 1
    # A grace slash belongs to the flag it crosses
    flags = [e for e in ink if e.cls == "flag"]
    for e in flags:
        if e.name and "grace" in e.name:
            for f in flags:
                if f is not e and f.bbox[0] < e.bbox[2] and f.bbox[2] > e.bbox[0] and f.bbox[1] < e.bbox[3] and f.bbox[3] > e.bbox[1]:
                    f.obj = e.obj

    # Candidate pairs from coarse geometry
    boxes = [box(*e.bbox).buffer(MARGIN, join_style="mitre") for e in ink]
    tree = shapely.STRtree(boxes)
    left, right = tree.query(boxes, predicate="intersects")
    pairs = [(int(a), int(b)) for a, b in zip(left, right) if a < b]
    skip_cls = {("notehead", "staffline"), ("staffline", "stem"), ("barline", "staffline"), ("clef", "staffline"),
                ("staffline", "timesig"), ("rest", "staffline"), ("brace", "staffline"), ("brackettip", "staffline"),
                ("ledger", "notehead"), ("ledger", "stem"), ("staffline", "staffline"),
                ("accidental", "staffline"), ("beam", "staffline"), ("beam", "stem"), ("flag", "staffline"),
                ("curve", "staffline"), ("keysig", "staffline")}
    contacts = []
    near = []
    for a, b in pairs:
        ea, eb = ink[a], ink[b]
        key = tuple(sorted((ea.cls or "", eb.cls or "")))
        if key in skip_cls:
            continue
        if ea.obj == eb.obj:
            continue
        if key == ("notehead", "stem"):
            hd, st_ = (ea, eb) if ea.cls == "notehead" else (eb, ea)
            x = st_.extra["vl"][0]
            ssl = nearest_staff(staves, (hd.bbox[1] + hd.bbox[3]) / 2)
            ssv = ssl["ss"] if ssl else ss_default
            if min(abs(x - hd.bbox[0]), abs(x - hd.bbox[2])) < 0.3 * ssv:
                continue
        if key == ("flag", "stem"):
            fl, st_ = (ea, eb) if ea.cls == "flag" else (eb, ea)
            if fl.extra.get("stem_seq") == st_.seq:
                continue
        try:
            dc = dist(ea, eb, COARSE)
        except Exception as ex:  # noqa: BLE001
            dc = -1
        if dc > 2 * COARSE + NEAR:
            continue
        try:
            df = dist(ea, eb, FINE)
        except Exception:  # noqa: BLE001
            df = dc
        if df > NEAR:
            continue
        rec = {"a": desc(ea, links), "b": desc(eb, links), "d": df}
        pt, area = contact_point(ea, eb, FINE)
        rec["pt"] = pt
        rec["area"] = area
        if df <= 0:
            contacts.append(rec)
        else:
            try:
                rec["d_finest"] = dist(ea, eb, FINEST)
            except Exception:  # noqa: BLE001
                rec["d_finest"] = None
            try:
                rec["d_curve"] = bezier_refine(ea, eb)
            except Exception:  # noqa: BLE001
                rec["d_curve"] = None
            near.append(rec)
    # Nearest note head of each contact
    heads = [e for e in ink if e.cls == "notehead"]
    hb = np.array([e.bbox for e in heads]) if heads else np.zeros((0, 4))
    for rec in contacts + near:
        x, y = rec["pt"]
        if x is None or not len(hb):
            rec["head"] = None
            continue
        dx = np.maximum(np.maximum(hb[:, 0] - x, 0), x - hb[:, 2])
        dy = np.maximum(np.maximum(hb[:, 1] - y, 0), y - hb[:, 3])
        k = int(np.argmin(dx * dx + dy * dy))
        h = heads[k]
        rec["head"] = links[h.link]["src"] if h.link is not None else None
        rec["head_d"] = float(math.hypot(dx[k], dy[k]))
    # Whiteouts over contacts
    whites = [e for e in els if e.kind == "white"]
    for rec in contacts:
        x, y = rec["pt"]
        if x is None:
            continue
        for w in whites:
            if w.bbox[0] <= x <= w.bbox[2] and w.bbox[1] <= y <= w.bbox[3]:
                rec["under_white"] = True
                break
    # Staff gaps and systems
    connectors = [e for e in ink if e.cls in ("barline", "brace", "brackettip") or (e.cls == "hbox" and False)]
    sys_of = []
    sysno = -1
    order = sorted(staves, key=lambda s: s["ys"][0])
    gaps = []
    for k, s in enumerate(order):
        if k == 0:
            sysno = 0
        else:
            u = order[k - 1]
            linked = False
            for c in connectors:
                if c.bbox[1] <= u["ys"][-1] + 0.2 and c.bbox[3] >= s["ys"][0] - 0.2 and c.bbox[0] < max(u["x1"], s["x1"]) and c.bbox[2] > min(u["x0"], s["x0"]) - 30:
                    linked = True
                    break
            gap = s["ys"][0] - u["ys"][-1]
            gaps.append({"upper": u["id"], "lower": s["id"], "within": linked, "gap_pt": gap,
                         "gap_ss_upper": gap / u["ss"], "gap_ss_lower": gap / s["ss"],
                         "ss_upper": u["ss"], "ss_lower": s["ss"], "y": u["ys"][-1]})
            if not linked:
                sysno += 1
        s["system"] = sysno
    # Ink extents
    W, H = page.rect.width, page.rect.height
    inkx1 = max((e.bbox[2] for e in ink), default=0)
    right = sorted(ink, key=lambda e: -e.bbox[2])[:5]
    outside = [desc(e, links) | {"bbox": e.bbox} for e in ink
               if e.bbox[0] < 0 or e.bbox[1] < 0 or e.bbox[2] > W or e.bbox[3] > H]
    systems = defaultdict(list)
    for s in staves:
        systems[s["system"]].append(s)
    sysinfo = []
    for k, lst in sorted(systems.items()):
        ytop = min(s["ys"][0] for s in lst) - 4 * lst[0]["ss"]
        ybot = max(s["ys"][-1] for s in lst) + 4 * lst[0]["ss"]
        sx1 = max(s["x1"] for s in lst)
        members = [e for e in ink if ytop <= (e.bbox[1] + e.bbox[3]) / 2 <= ybot]
        mx = max(members, key=lambda e: e.bbox[2]) if members else None
        sysinfo.append({"system": k, "staves": [s["id"] for s in lst], "staff_x0": min(s["x0"] for s in lst),
                        "staff_x1": sx1, "line_th": lst[0]["th"], "line_cap": lst[0]["cap"],
                        "ink_x1": mx.bbox[2] if mx else None, "ink_x1_el": desc(mx, links) if mx else None})
    rep = {
        "page": pno + 1, "w": W, "h": H,
        "staves": [{"id": s["id"], "ys": s["ys"], "ss": s["ss"], "x0": s["x0"], "x1": s["x1"], "th": s["th"],
                    "cap": s["cap"], "system": s["system"]} for s in staves],
        "gaps": gaps, "systems": sysinfo, "ink_x1": inkx1,
        "right": [desc(e, links) | {"x1": e.bbox[2]} for e in right],
        "outside": outside, "contacts": contacts, "near": near,
        "n_el": len(ink), "n_links": len(links),
        "classes": dict(sorted(defaultdict(int, {}).items())),
    }
    cnt = defaultdict(int)
    for e in ink:
        cnt[e.cls] += 1
    rep["classes"] = dict(cnt)
    return rep


SOURCES = {}


def source_token(src):
    if not src or not SOURCE_ROOT:
        return None
    m = re.match(r"^(.*):(\d+):(\d+):(\d+)$", src)
    if not m:
        return None
    path, line, char = m.group(1), int(m.group(2)), int(m.group(3))
    if path not in SOURCES:
        try:
            with open(f"{SOURCE_ROOT}/{path}", encoding="utf-8", errors="replace") as f:
                SOURCES[path] = f.read().split("\n")
        except OSError:
            SOURCES[path] = None
    lines = SOURCES[path]
    if not lines or line - 1 >= len(lines):
        return None
    return lines[line - 1][char:char + 24]


SOURCE_ROOT = None


def desc(e, links):
    d = {"i": e.i, "cls": e.cls, "kind": e.kind, "bbox": [round(v, 4) for v in e.bbox], "staff": e.staff, "obj": e.obj,
         "seq": e.seq}
    if e.name:
        d["name"] = e.name
    if e.text:
        d["text"] = e.text
    if e.font:
        d["font"] = e.font
    if e.sw:
        d["sw"] = e.sw
    if e.link is not None:
        d["src"] = links[e.link]["src"]
        d["lrect"] = [round(v, 3) for v in links[e.link]["rect"]]
        d["tok"] = source_token(d["src"])
    if e.cls == "staffline":
        d["line"] = e.extra.get("line")
        d["nlines"] = e.extra.get("nlines")
    if e.extra.get("nsrc"):
        d["nsrc"] = e.extra["nsrc"]
    if "origin" in e.extra:
        d["origin"] = [round(v, 4) for v in e.extra["origin"]]
    if e.kind == "path":
        d["type"] = e.extra.get("type")
        if e.extra.get("dashes") not in (None, "[] 0"):
            d["dashes"] = e.extra.get("dashes")
    return d


def main():
    global SOURCE_ROOT
    pdf, out = sys.argv[1], sys.argv[2]
    if len(sys.argv) > 3:
        SOURCE_ROOT = sys.argv[3]
    doc = fitz.open(pdf)
    pages = []
    for pno in range(doc.page_count):
        try:
            pages.append(page_report(doc, pno))
        except Exception as ex:  # noqa: BLE001
            import traceback
            pages.append({"page": pno + 1, "error": traceback.format_exc()})
    with gzip.open(out, "wt") as f:
        json.dump({"pdf": pdf, "pages": pages}, f)
    nc = sum(len(p.get("contacts", [])) for p in pages)
    nn = sum(len(p.get("near", [])) for p in pages)
    ne = sum(1 for p in pages if "error" in p)
    print(f"{pdf}: {len(pages)} pages, {nc} contacts, {nn} near misses, {ne} errors")


if __name__ == "__main__":
    main()
