# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Vector geometry of the ink of a LilyPond PDF page, after geom.py of
# mutopia/2026-12-25-review-1182f, with a fine stage.  Each glyph is the
# polygon of its outline from the embedded font and each path the polygon
# of its fill and of its stroke, with its width, caps, joins, and dashes.
# Candidate pairs come from a coarse flattening (24 segments a curve);
# each pair that is not a normal case is then measured again on a fine
# flattening, whose chords stay within FINE_TOL of the curves (an a priori
# bound from the second derivative), with round caps and joins drawn with
# 256 segments a quarter circle.  For near misses, curve_distance gives a
# second measure on the curves themselves: the least distance between the
# Bezier segments and lines of the two outlines, found by a grid search and
# a bounded quasi-Newton refinement, less the half widths of their strokes.
import io
import math
import collections
import numpy as np
import pymupdf
import shapely
from shapely.geometry import Polygon, LineString
from shapely.ops import unary_union, substring
from shapely.validation import make_valid
from fontTools.cffLib import CFFFontSet
from fontTools.ttLib import TTFont
from fontTools.pens.basePen import BasePen
from scipy.optimize import minimize

NSEG = 24
FINE_TOL = 1e-6
QSEGS_FINE = 256
EMPTY = Polygon()


def polygonal(g):
    if g is None or g.is_empty:
        return EMPTY
    if g.geom_type in ("Polygon", "MultiPolygon"):
        return g
    if hasattr(g, "geoms"):
        parts = [polygonal(p) for p in g.geoms]
        parts = [p for p in parts if not p.is_empty]
        return unary_union(parts) if parts else EMPTY
    return EMPTY


def valid(g):
    return g if g.is_valid else polygonal(make_valid(g))


def n_cubic(p0, p1, p2, p3, tol):
    """Segments that keep a cubic within TOL of its chords."""
    if tol is None:
        return NSEG
    d1 = math.hypot(p0[0] - 2 * p1[0] + p2[0], p0[1] - 2 * p1[1] + p2[1])
    d2 = math.hypot(p1[0] - 2 * p2[0] + p3[0], p1[1] - 2 * p2[1] + p3[1])
    m = 6 * max(d1, d2)
    return max(1, min(200000, math.ceil(math.sqrt(m / (8 * tol))))) if m > 0 else 1


def n_quad(p0, p1, p2, tol):
    if tol is None:
        return NSEG
    m = 2 * math.hypot(p0[0] - 2 * p1[0] + p2[0], p0[1] - 2 * p1[1] + p2[1])
    return max(1, min(200000, math.ceil(math.sqrt(m / (8 * tol))))) if m > 0 else 1


def cubic_points(p0, a, b, c, n):
    t = np.arange(1, n + 1) / n
    m = 1 - t
    x = m ** 3 * p0[0] + 3 * m * m * t * a[0] + 3 * m * t * t * b[0] + t ** 3 * c[0]
    y = m ** 3 * p0[1] + 3 * m * m * t * a[1] + 3 * m * t * t * b[1] + t ** 3 * c[1]
    return list(zip(x.tolist(), y.tolist()))


def quad_points(p0, a, b, n):
    t = np.arange(1, n + 1) / n
    m = 1 - t
    x = m * m * p0[0] + 2 * m * t * a[0] + t * t * b[0]
    y = m * m * p0[1] + 2 * m * t * a[1] + t * t * b[1]
    return list(zip(x.tolist(), y.tolist()))


class FlatPen(BasePen):
    """Flattens a glyph outline; TOL in font units, or None for NSEG."""

    def __init__(self, tol=None):
        super().__init__(None)
        self.tol = tol
        self.contours, self.pts = [], None
        self.prims, self.start = [], None

    def _moveTo(self, p):
        self._flush()
        self.pts = [p]
        self.start = p

    def _lineTo(self, p):
        self.prims.append(("L", self.pts[-1], p))
        self.pts.append(p)

    def _curveToOne(self, a, b, c):
        p0 = self.pts[-1]
        self.prims.append(("C", p0, a, b, c))
        self.pts.extend(cubic_points(p0, a, b, c, n_cubic(p0, a, b, c, self.tol)))

    def _qCurveToOne(self, a, b):
        p0 = self.pts[-1]
        # Degree elevation, so that every curve is a cubic
        c1 = (p0[0] + 2 / 3 * (a[0] - p0[0]), p0[1] + 2 / 3 * (a[1] - p0[1]))
        c2 = (b[0] + 2 / 3 * (a[0] - b[0]), b[1] + 2 / 3 * (a[1] - b[1]))
        self.prims.append(("C", p0, c1, c2, b))
        self.pts.extend(quad_points(p0, a, b, n_quad(p0, a, b, self.tol)))

    def _flush(self):
        if self.pts and len(self.pts) > 2:
            if self.start is not None and self.pts[-1] != self.start:
                self.prims.append(("L", self.pts[-1], self.start))
            self.contours.append(np.array(self.pts, float))
        self.pts = None

    def _closePath(self):
        self._flush()

    def _endPath(self):
        self._flush()


class Font:
    def __init__(self, buf, ext):
        self.cache = {}
        if ext == "cff":
            cff = CFFFontSet()
            cff.decompile(io.BytesIO(buf), None)
            top = cff[cff.fontNames[0]]
            cs = top.CharStrings
            self.names = list(top.charset)
            self.scale = top.FontMatrix[0]
            self.drawf = lambda n, pen: cs[n].draw(pen)
        else:
            tt = TTFont(io.BytesIO(buf))
            gs = tt.getGlyphSet()
            self.names = tt.getGlyphOrder()
            if "CFF " in tt:
                self.scale = tt["CFF "].cff.topDictIndex[0].FontMatrix[0]
            else:
                self.scale = 1 / tt["head"].unitsPerEm
            self.drawf = lambda n, pen: gs[n].draw(pen)

    def outline(self, gid, tol=None):
        """Name, flattened contours, and primitives of glyph GID."""
        key = (gid, None if tol is None else round(math.log2(tol), 1))
        if key not in self.cache:
            name = self.names[gid] if 0 <= gid < len(self.names) else f"gid{gid}"
            pen = FlatPen(tol)
            try:
                self.drawf(name, pen)
                pen._flush()
            except Exception:
                pen.contours, pen.prims = [], []
            self.cache[key] = (name, pen.contours, pen.prims)
        return self.cache[key]


class FontCache:
    def __init__(self, doc):
        self.doc, self.byxref = doc, {}

    def page_fonts(self, pno):
        out = {}
        for xref, ext, typ, base, name, enc, *rest in self.doc.get_page_fonts(pno):
            if xref not in self.byxref:
                try:
                    fb = self.doc.extract_font(xref)
                    self.byxref[xref] = Font(fb[3], fb[1]) if fb[3] else None
                except Exception:
                    self.byxref[xref] = None
            out[base.split("+", 1)[-1]] = self.byxref[xref]
        return out


def white(c):
    return c is not None and len(c) > 0 and all(v > 0.95 for v in c)


DYN = set("fpmrszn")
DIGITS = {"zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"}


def glyph_class(font, name):
    if not ("Emmentaler" in font or "feta" in font.lower()):
        return "text"
    if "Brace" in font or name.startswith("brace"):
        return "brace"
    n = name
    for pre, cls in (("noteheads.", "head"), ("flags.", "flag"), ("accidentals.", "acc"), ("rests.", "rest"),
                     ("dots.", "dot"), ("clefs.", "clef"), ("timesig.", "timesig"), ("brackettips.", "brtip"),
                     ("pedal.", "pedal"), ("ties.lyric", "lyrictie")):
        if n.startswith(pre):
            return cls
    if n.startswith("scripts.arpeggio") or n == "scripts.trill_element" or n.startswith("scripts.trilelement"):
        return "arp"
    if n.startswith("scripts."):
        return "script"
    if n in DYN:
        return "dyn"
    if n in DIGITS:
        return "digit"
    if n.startswith("fattened."):
        return "fing"
    return "other"


def subpaths(d, tol=None):
    """Subpaths of a drawing as (points, closed), curves flattened to TOL
    (None for NSEG segments a curve)."""
    out, cur = [], None

    def close_cur():
        nonlocal cur
        if cur:
            out.append([cur, False])
        cur = None

    for it in d["items"]:
        k = it[0]
        if k in ("l", "c"):
            p = it[1]
            if cur is None or math.hypot(cur[-1][0] - p.x, cur[-1][1] - p.y) > 1e-3:
                close_cur()
                cur = [(p.x, p.y)]
            if k == "l":
                cur.append((it[2].x, it[2].y))
            else:
                a, b, c = (it[2].x, it[2].y), (it[3].x, it[3].y), (it[4].x, it[4].y)
                p0 = (p.x, p.y)
                cur.extend(cubic_points(p0, a, b, c, n_cubic(p0, a, b, c, tol)))
        elif k == "re":
            close_cur()
            r = it[1]
            out.append([[(r.x0, r.y0), (r.x1, r.y0), (r.x1, r.y1), (r.x0, r.y1), (r.x0, r.y0)], True])
        elif k == "qu":
            close_cur()
            q = it[1]
            pts = [q.ul, q.ur, q.lr, q.ll, q.ul]
            out.append([[(p.x, p.y) for p in pts], True])
    close_cur()
    if d.get("closePath"):
        for sp in out:
            sp[1] = True
    for sp in out:
        pts = sp[0]
        if len(pts) > 2 and math.hypot(pts[0][0] - pts[-1][0], pts[0][1] - pts[-1][1]) < 1e-3:
            sp[1] = True
    return out


def parse_dashes(s):
    if not s:
        return None
    try:
        arr, phase = s.rsplit("]", 1)
        nums = [float(x) for x in arr.strip("[ ").split()]
        phase = float(phase.strip() or 0)
    except Exception:
        return None
    if not nums or all(n == 0 for n in nums):
        return None
    if len(nums) % 2:
        nums = nums * 2
    return nums, phase


def dash_pieces(line, dashes):
    nums, phase = dashes
    total = sum(nums)
    L = line.length
    pos, i, on = -(phase % total), 0, True
    pieces = []
    while pos < L:
        seg = nums[i % len(nums)]
        s, e = max(pos, 0), min(pos + seg, L)
        if on and e >= s and e > 0:
            pieces.append(substring(line, s, e))
        pos += seg
        i += 1
        on = not on
    return pieces


CAP = {0: "flat", 1: "round", 2: "square"}
JOIN = {0: "mitre", 1: "round", 2: "bevel"}


def stroke_width(d):
    w = d.get("width") or 0.0
    return max(w, 0.1)


def drawing_geom(d, tol=None):
    sps = subpaths(d, tol)
    t = d["type"]
    qs = 6 if tol is None else QSEGS_FINE
    parts = []
    if "f" in t:
        g = EMPTY
        for pts, closed in sps:
            if len(pts) >= 3:
                p = valid(Polygon(pts))
                if not p.is_empty:
                    g = g.symmetric_difference(p) if d.get("even_odd") else g.union(p)
        parts.append(g)
    if "s" in t:
        w = stroke_width(d)
        lc = d.get("lineCap") or (0,)
        lc = int(lc[0] if isinstance(lc, (tuple, list)) else lc)
        lj = int(d.get("lineJoin") or 0)
        dashes = parse_dashes(d.get("dashes"))
        for pts, closed in sps:
            if closed and pts[0] != pts[-1]:
                pts = pts + [pts[0]]
            if len(pts) < 2:
                continue
            ln = LineString(pts)
            lines = dash_pieces(ln, dashes) if dashes else [ln]
            for l2 in lines:
                if l2.length == 0 and lc != 1:
                    continue
                parts.append(l2.buffer(w / 2, cap_style=CAP.get(lc, "flat"), join_style=JOIN.get(lj, "mitre"),
                                       mitre_limit=10, quad_segs=qs))
    parts = [polygonal(p) for p in parts if p is not None and not p.is_empty]
    return valid(unary_union(parts)) if parts else EMPTY


def drawing_prims(d):
    """Lines and cubics of a drawing in page coordinates, with the half
    width of its stroke."""
    hw = stroke_width(d) / 2 if "s" in d["type"] else 0.0
    out = []
    for it in d["items"]:
        k = it[0]
        if k == "l":
            out.append((("L", (it[1].x, it[1].y), (it[2].x, it[2].y)), hw))
        elif k == "c":
            out.append((("C",) + tuple((p.x, p.y) for p in it[1:5]), hw))
        elif k == "re":
            r = it[1]
            c = [(r.x0, r.y0), (r.x1, r.y0), (r.x1, r.y1), (r.x0, r.y1)]
            out += [(("L", c[i], c[(i + 1) % 4]), hw) for i in range(4)]
        elif k == "qu":
            q = it[1]
            c = [(q.ul.x, q.ul.y), (q.ur.x, q.ur.y), (q.lr.x, q.lr.y), (q.ll.x, q.ll.y)]
            out += [(("L", c[i], c[(i + 1) % 4]), hw) for i in range(4)]
    return out


def item_points(d):
    pts = []
    for it in d["items"]:
        for v in it[1:]:
            if isinstance(v, pymupdf.Point):
                pts.append((v.x, v.y))
            elif isinstance(v, pymupdf.Rect):
                pts += [(v.x0, v.y0), (v.x1, v.y1)]
            elif isinstance(v, pymupdf.Quad):
                pts += [(p.x, p.y) for p in (v.ul, v.ur, v.ll, v.lr)]
    return pts


def point_box(d):
    pts = item_points(d)
    if not pts:
        return None
    return (min(p[0] for p in pts), min(p[1] for p in pts), max(p[0] for p in pts), max(p[1] for p in pts))


def staff_lines(drawings):
    """Staves of the page as dicts top, bottom, ss, x0, x1, lines."""
    hs = []
    for d in drawings:
        for it in d["items"]:
            if it[0] == "l":
                p, q = it[1], it[2]
                if abs(p.y - q.y) < 0.02 and abs(q.x - p.x) > 40:
                    hs.append(((p.y + q.y) / 2, min(p.x, q.x), max(p.x, q.x)))
            elif it[0] == "re":
                r = it[1]
                if r.height < 1.2 and r.width > 40:
                    hs.append(((r.y0 + r.y1) / 2, r.x0, r.x1))
    groups = []
    for y, x0, x1 in hs:
        for g in groups:
            if abs(g[0] - x0) < 0.6 and abs(g[1] - x1) < 0.6:
                g[2].append(y)
                break
        else:
            groups.append([x0, x1, [y]])
    staves = []
    for x0, x1, ys in groups:
        ys = sorted(set(round(y, 4) for y in ys))
        used = set()
        for i, y in enumerate(ys):
            if y in used:
                continue
            for z in ys[i + 1:]:
                dd = z - y
                if dd > 15:
                    break
                if dd < 2:
                    continue
                run = [y + k * dd for k in range(5)]
                hits = [next((w for w in ys if abs(w - r) < 0.08), None) for r in run]
                if all(h is not None for h in hits):
                    ss = (hits[4] - hits[0]) / 4
                    staves.append(dict(top=hits[0], bottom=hits[4], ss=ss, x0=x0, x1=x1, lines=hits))
                    used.update(hits)
                    break
    staves.sort(key=lambda s: (s["top"], s["x0"]))
    return staves


def is_staff_drawing(d, staves):
    if not staves:
        return False
    for it in d["items"]:
        if it[0] == "l":
            p, q = it[1], it[2]
            if not (abs(p.y - q.y) < 0.02 and abs(q.x - p.x) > 40):
                return False
            y, x0, x1 = (p.y + q.y) / 2, min(p.x, q.x), max(p.x, q.x)
        elif it[0] == "re":
            r = it[1]
            if not (r.height < 1.2 and r.width > 40):
                return False
            y, x0, x1 = (r.y0 + r.y1) / 2, r.x0, r.x1
        else:
            return False
        if not any(abs(y - ly) < 0.1 and abs(x0 - s["x0"]) < 0.6 and abs(x1 - s["x1"]) < 0.6
                   for s in staves for ly in s["lines"]):
            return False
    return True


def staff_for(x, y, staves, margin):
    best = None
    for s in staves:
        if s["x0"] - 2 <= x <= s["x1"] + 2 and s["top"] - margin <= y <= s["bottom"] + margin:
            dist = 0 if s["top"] <= y <= s["bottom"] else min(abs(y - s["top"]), abs(y - s["bottom"]))
            if best is None or dist < best[0]:
                best = (dist, s)
    return best[1] if best else None


def vertical_items(items):
    for it in items:
        if it[0] == "l":
            if abs(it[1].x - it[2].x) > 0.05:
                return False
        elif it[0] == "re":
            if it[1].height <= it[1].width:
                return False
        else:
            return False
    return True


def bar_line(box, staves, ss):
    if box is None:
        return False
    x0, y0, x1, y1 = box
    cx = (x0 + x1) / 2
    here = [s for s in staves if s["x0"] - 1 <= cx <= s["x1"] + 1]
    tol = 0.35
    top = any(abs(y0 - s["top"]) < tol or abs(y0 - s["bottom"]) < tol for s in here)
    bot = any(abs(y1 - s["bottom"]) < tol or abs(y1 - s["top"]) < tol for s in here)
    return top and bot and (y1 - y0) > 0.9 * ss


def classify(dtype, items, closed_sub, dashed, curved, g, box, staves, ss):
    x0, y0, x1, y1 = g.bounds
    w, h = x1 - x0, y1 - y0
    if dashed:
        return "dashed"
    if (w <= 0.45 * ss and h > 0.9 * ss) or (vertical_items(items) and h > 2 * w and h > 0.9 * ss):
        return "bar" if bar_line(box, staves, ss) else "stem"
    single = dtype == "s" and len(items) == 1 and items[0][0] == "l"
    slope = abs(items[0][2].y - items[0][1].y) if single else 0.0
    # A stroked line that is not level is a tuplet bracket half or a
    # hook, never a ledger line; a thick level line is the bar of a
    # multi-measure rest.
    if single and slope > 0.05:
        return "diag"
    if single and h > 0.4 * ss and w > 2 * ss:
        return "mmrest"
    if h <= 0.4 * ss and w > 0.6 * ss and not curved:
        cy, cx = (y0 + y1) / 2, (x0 + x1) / 2
        near = [s for s in staves if s["x0"] - 2 <= cx <= s["x1"] + 2
                and s["top"] - 8 * s["ss"] <= cy <= s["bottom"] + 8 * s["ss"]]
        inside = any(s["top"] - 0.2 * s["ss"] < cy < s["bottom"] + 0.2 * s["ss"] for s in near)
        if near and not inside and w < 6 * ss:
            for s in near:
                ref = s["top"] if cy < s["top"] else s["bottom"]
                k = abs(cy - ref) / s["ss"]
                if abs(k - round(k)) < 0.15:
                    return "ledger"
        return "hline"
    if curved:
        return "curve"
    if dtype == "s" and len(items) == 1 and items[0][0] == "l":
        return "diag"
    if "f" in dtype or closed_sub:
        return "beam"
    return "bracket"


def page_objects(doc, page, fonts):
    """Objects of the page as drawn: dicts cls, name, geom, seqno, sid,
    src; and the white objects that cover ink, as (seqno, geom)."""
    drawings = page.get_drawings()
    staves = staff_lines(drawings)
    ss = staves[0]["ss"] if staves else 5.0
    raw, erasers = [], []
    for d in drawings:
        if d.get("fill_opacity") == 0 and d.get("stroke_opacity") == 0:
            continue
        fill, color = d.get("fill"), d.get("color")
        is_white = (("f" not in d["type"]) or white(fill)) and (("s" not in d["type"]) or white(color))
        g = drawing_geom(d)
        if g.is_empty:
            continue
        if is_white:
            erasers.append((d["seqno"], g))
            continue
        if is_staff_drawing(d, staves):
            raw.append(dict(cls="staff", geom=g, seqno=d["seqno"], d=[d], box=None))
            continue
        # LilyPond 2.26 draws a box with rounded corners as a fill and a
        # stroke of the same box; take the two as one object.
        p = raw[-1] if raw else None
        box = point_box(d)
        if p is not None and p["cls"] is None and d["seqno"] == p["seqno"] + 1 and box is not None \
                and p["box"] is not None and all(abs(u - v) < 0.05 for u, v in zip(box, p["box"])):
            p["geom"] = valid(p["geom"].union(g))
            p["seqno"] = d["seqno"]
            p["d"].append(d)
            continue
        raw.append(dict(cls=None, geom=g, seqno=d["seqno"], d=[d], box=box))
    objs = []
    for r in raw:
        g = r["geom"]
        if r["cls"] == "staff":
            cls = "staff"
        else:
            ds = r["d"]
            items = [it for d in ds for it in d["items"]]
            dtype = "".join(sorted(set("".join(d["type"] for d in ds))))
            dashed = any("s" in d["type"] and parse_dashes(d.get("dashes")) for d in ds)
            curved = any(it[0] == "c" for it in items)
            closed_sub = any(d.get("closePath") for d in ds) or any(
                closed and len(pts) >= 4 for d in ds for pts, closed in subpaths(d))
            st = staff_for((g.bounds[0] + g.bounds[2]) / 2, (g.bounds[1] + g.bounds[3]) / 2, staves, 10 * ss)
            cls = classify(dtype, items, closed_sub, dashed, curved, g, r["box"], staves, st["ss"] if st else ss)
        objs.append(dict(cls=cls, name=cls, geom=g, seqno=r["seqno"], sid=None, src=("d", r["d"])))
    glyphs = []
    for sid, span in enumerate(page.get_texttrace()):
        if span.get("type") == 3 or span.get("opacity", 1) == 0:
            continue
        f = fonts.get(span["font"])
        if f is None:
            continue
        size = span["size"]
        dx, dy = span["dir"]
        k = f.scale * size
        is_w = white(span.get("color"))
        lw = span.get("linewidth") or 0.0
        stroked = span.get("type") in (1, 2) and lw > 0
        for ucs, gid, (ox, oy), bbox in span["chars"]:
            src = ("g", f, gid, ox, oy, k, dx, dy, lw if stroked else 0.0)
            name, g = glyph_geom(src, None)
            if g.is_empty:
                continue
            if is_w:
                erasers.append((span["seqno"], g))
                continue
            cls = glyph_class(span["font"], name)
            glyphs.append(dict(cls=cls, name=name, geom=g, seqno=span["seqno"], sid=sid, font=span["font"],
                               size=size, base=oy if abs(dy) < 1e-6 else None, src=src))
    for o in glyphs:
        if o["cls"] == "digit":
            b = o["geom"].bounds
            st = staff_for((b[0] + b[2]) / 2, (b[1] + b[3]) / 2, staves, 0)
            o["cls"] = "timesig" if st and b[3] - b[1] > 1.5 * st["ss"] else "fing"
    objs += glyphs
    return objs, staves, ss, erasers


def glyph_geom(src, tol):
    _, f, gid, ox, oy, k, dx, dy, lw = src
    name, contours, _ = f.outline(gid, None if tol is None else tol / k)
    g = EMPTY
    for c in contours:
        x = ox + k * (c[:, 0] * dx + c[:, 1] * dy)
        y = oy + k * (c[:, 0] * dy - c[:, 1] * dx)
        p = valid(Polygon(np.column_stack([x, y])))
        if not p.is_empty:
            g = valid(g.symmetric_difference(p))
    if lw > 0:
        g = valid(g.buffer(lw / 2, quad_segs=6 if tol is None else QSEGS_FINE))
    return name, g


def fine_geom(o):
    if "fine" not in o:
        src = o["src"]
        if src[0] == "d":
            parts = [drawing_geom(d, FINE_TOL) for d in src[1]]
            parts = [p for p in parts if not p.is_empty]
            o["fine"] = valid(unary_union(parts)) if parts else EMPTY
        else:
            o["fine"] = glyph_geom(src, FINE_TOL)[1]
    return o["fine"]


def prims(o):
    src = o["src"]
    if src[0] == "d":
        return [p for d in src[1] for p in drawing_prims(d)]
    _, f, gid, ox, oy, k, dx, dy, lw = src
    _, _, ps = f.outline(gid, None)

    def tr(p):
        return (ox + k * (p[0] * dx + p[1] * dy), oy + k * (p[0] * dy - p[1] * dx))

    return [((p[0],) + tuple(tr(q) for q in p[1:]), lw / 2) for p in ps]


def prim_eval(p, t):
    if p[0] == "L":
        a, b = np.array(p[1]), np.array(p[2])
        return a + np.outer(t, b - a) if np.ndim(t) else a + t * (b - a)
    a, b, c, d = (np.array(q) for q in p[1:])
    t = np.asarray(t, float)
    m = 1 - t
    if np.ndim(t):
        return (np.outer(m ** 3, a) + np.outer(3 * m * m * t, b) + np.outer(3 * m * t * t, c) + np.outer(t ** 3, d))
    return m ** 3 * a + 3 * m * m * t * b + 3 * m * t * t * c + t ** 3 * d


def prim_box(p, hw):
    pts = np.array(p[1:])
    return (pts[:, 0].min() - hw, pts[:, 1].min() - hw, pts[:, 0].max() + hw, pts[:, 1].max() + hw)


def prim_distance(p, q):
    grid = np.linspace(0, 1, 65)
    a = prim_eval(p, grid)
    b = prim_eval(q, grid)
    d2 = ((a[:, None, :] - b[None, :, :]) ** 2).sum(axis=2)
    best = math.sqrt(d2.min())
    idx = np.argsort(d2, axis=None)[:3]
    for ix in idx:
        i, j = np.unravel_index(ix, d2.shape)

        def f(v):
            return float(((prim_eval(p, v[0]) - prim_eval(q, v[1])) ** 2).sum())

        r = minimize(f, [grid[i], grid[j]], method="L-BFGS-B", bounds=[(0, 1), (0, 1)],
                     options=dict(ftol=1e-24, gtol=1e-16, maxiter=500))
        best = min(best, math.sqrt(max(r.fun, 0.0)))
    return best


def curve_distance(oa, ob, slack):
    """Least distance between the outlines of OA and OB on their curves,
    less the half widths of their strokes."""
    pa, pb = prims(oa), prims(ob)
    best = math.inf
    for p, hp in pa:
        bp = prim_box(p, hp)
        for q, hq in pb:
            bq = prim_box(q, hq)
            gap = max(bq[0] - bp[2], bp[0] - bq[2], bq[1] - bp[3], bp[1] - bq[3], 0)
            if gap > slack:
                continue
            best = min(best, prim_distance(p, q) - hp - hq)
    return best


NATURAL = set()
for a, bs in {
    "staff": ["head", "acc", "clef", "timesig", "rest", "flag", "stem", "bar", "beam", "curve", "arp", "brtip"],
    "ledger": ["head", "stem", "ledger", "rest"],
    "mmrest": ["staff", "stem"],
    "stem": ["flag", "beam"],
    "bar": ["bar", "brtip", "curve", "dashed", "diag"],
    "timesig": ["timesig"],
    "arp": ["arp"],
    "pedal": ["pedal"],
    "brtip": ["beam"],
    "lyrictie": ["text"],
}.items():
    for b in bs:
        NATURAL.add((a, b))
        NATURAL.add((b, a))

LINES = {"diag", "hline", "stem", "bracket", "dashed"}
SPAN_WORDS = {"text", "dyn", "fing"}


def head_pair(a, b, staves):
    """Kind of a contact of two note heads: unison (merged, the same box),
    third (one column, a staff space apart), second (a step apart on the
    two sides of a stem), or other."""
    ba, bb = a["geom"].bounds, b["geom"].bounds
    ca = ((ba[0] + ba[2]) / 2, (ba[1] + ba[3]) / 2)
    cb = ((bb[0] + bb[2]) / 2, (bb[1] + bb[3]) / 2)
    st = staff_for(ca[0], ca[1], staves, 30) if staves else None
    ss = st["ss"] if st else 5.0
    dx, dy = abs(ca[0] - cb[0]), abs(ca[1] - cb[1])
    if dx < 0.05 * ss and dy < 0.05 * ss:
        return "unison"
    if dx < 0.1 * ss and abs(dy - ss) < 0.1 * ss:
        return "third"
    if abs(dy - ss / 2) < 0.1 * ss and dx > 0.5 * ss:
        return "second"
    return "other"


def natural(a, b, contact, shared_stem=False, region=None, staves=None):
    """Kind of a normal contact, or None."""
    ca, cb = a["cls"], b["cls"]
    if {ca, cb} == {"flag", "head"} and shared_stem:
        return "flag-own-head"
    if (ca, cb) in NATURAL:
        return f"{min(ca, cb)}-{max(ca, cb)}"
    if ca == "head" and cb == "head":
        k = head_pair(a, b, staves)
        return None if k == "other" else "heads-" + k
    if a["sid"] is not None and a["sid"] == b["sid"] and ca == cb and ca in SPAN_WORDS:
        return "one-word"
    if ca == "text" and cb == "text" and a.get("base") is not None and b.get("base") is not None \
            and abs(a["base"] - b["base"]) < 0.1 * max(a["size"], b["size"]):
        return "one-line"
    if {ca, cb} == {"script", "arp"}:
        n = a["name"] if ca == "script" else b["name"]
        if "trill" in n:
            return "trill-line"
    if ca == "flag" and cb == "flag" and ("grace" in a["name"] or "grace" in b["name"]):
        return "grace-flag"
    if {ca, cb} == {"head", "stem"}:
        h, s = (a, b) if ca == "head" else (b, a)
        hx0, hy0, hx1, hy1 = h["geom"].bounds
        sx0, sy0, sx1, sy1 = s["geom"].bounds
        w = hx1 - hx0
        sx = (sx0 + sx1) / 2
        if sx <= hx0 + 0.22 * w or sx >= hx1 - 0.22 * w:
            return "stem-own-head"
    if ca in LINES and cb in LINES:
        ea = a["geom"].bounds
        eb = b["geom"].bounds
        rx0, ry0, rx1, ry1 = region
        dist = lambda x, y: math.hypot(max(rx0 - x, 0, x - rx1), max(ry0 - y, 0, y - ry1))
        near = lambda bb: min(dist(x, y) for x in (bb[0], bb[2]) for y in (bb[1], bb[3])) < 1.0
        if near(ea) and near(eb):
            return "line-junction"
    if {ca, cb} == {"curve", "stem"}:
        c = a if ca == "curve" else b
        bx0, _, bx1, _ = c["geom"].bounds
        if min(abs(contact[0] - bx0), abs(contact[0] - bx1)) < 3.0:
            return "curve-end-stem"
    if {ca, cb} == {"clef", "text"}:
        t = a if ca == "text" else b
        if t["name"] in DIGITS:
            return "clef-number"
    if ca == "acc" and cb == "acc" and a["name"] == b["name"] and all(
            abs(u - v) < 0.3 for u, v in zip(a["geom"].bounds, b["geom"].bounds)):
        return "acc-twice"
    if {ca, cb} == {"fing", "staff"} and staves is not None:
        f = a if ca == "fing" else b
        fy = (f["geom"].bounds[1] + f["geom"].bounds[3]) / 2
        fx = (f["geom"].bounds[0] + f["geom"].bounds[2]) / 2
        if any(s["x0"] <= fx <= s["x1"] and s["top"] - 0.5 * s["ss"] <= fy <= s["bottom"] + 0.5 * s["ss"] for s in staves):
            return "fing-in-staff"
    return None


def touched_lines(o, staff_obj, staves, region):
    """Indices 0 to 4 of the staff lines that the contact region meets."""
    y0, y1 = region[1], region[3]
    x = (region[0] + region[2]) / 2
    out = []
    for s in staves:
        if not (s["x0"] - 1 <= x <= s["x1"] + 1):
            continue
        for i, ly in enumerate(s["lines"]):
            if y0 - 0.3 <= ly <= y1 + 0.3:
                out.append((s, i))
    return out


def contacts(objs, staves, erasers, coarse_tol=0.1, keep_tol=0.05):
    """Contacts and near misses of OBJS, measured on the fine geometry,
    with the normal cases apart.  Returns (rows, normal_rows)."""
    geoms = [o["geom"] for o in objs]
    if not geoms:
        return [], []
    tree = shapely.STRtree(geoms)
    left, right = tree.query(geoms, predicate="dwithin", distance=coarse_tol)
    pairs = [(i, j) for i, j in zip(left.tolist(), right.tolist()) if i < j]
    stems = collections.defaultdict(set)
    for i, j in pairs:
        if objs[i]["cls"] == "stem":
            stems[j].add(i)
        if objs[j]["cls"] == "stem":
            stems[i].add(j)
    etree = shapely.STRtree([g for _, g in erasers]) if erasers else None
    out, normal = [], []
    for i, j in pairs:
        a, b = objs[i], objs[j]
        ga, gb = geoms[i], geoms[j]
        inter = ga.intersection(gb)
        if not inter.is_empty and inter.area > 0:
            reg = inter.bounds
        else:
            reg = shapely.shortest_line(ga, gb).bounds
        center = ((reg[0] + reg[2]) / 2, (reg[1] + reg[3]) / 2)
        kind = natural(a, b, center, bool(stems[i] & stems[j]), reg, staves)
        if kind is not None and kind != "curve-staff" and not kind.startswith("heads-"):
            continue
        fa, fb = fine_geom(a), fine_geom(b)
        finter = fa.intersection(fb)
        area = finter.area if not finter.is_empty else 0.0
        if area > 0 or fa.intersects(fb):
            dist = 0.0
            reg = finter.bounds if not finter.is_empty else reg
        else:
            dist = fa.distance(fb)
            if dist > keep_tol:
                continue
            reg = shapely.shortest_line(fa, fb).bounds
        center = ((reg[0] + reg[2]) / 2, (reg[1] + reg[3]) / 2)
        if (a["cls"], a["name"]) > (b["cls"], b["name"]):
            a, b = b, a
        row = dict(a=a, b=b, area=area, dist=dist, reg=reg, center=center, kind=kind or "", whiteout="")
        if kind == "curve-staff":
            c = a if a["cls"] == "curve" else b
            row["lines"] = ",".join(str(i) for _, i in touched_lines(c, None, staves, reg))
        if etree is not None and dist == 0:
            sa, sb = a["seqno"], b["seqno"]
            for k in etree.query(shapely.box(*reg)):
                seq, eg = erasers[k]
                if seq > min(sa, sb) and eg.intersects(shapely.box(*reg).buffer(0.01)):
                    row["whiteout"] = "under-whiteout" if seq > max(sa, sb) else "partly-whiteout"
                    break
        if dist < 0.01 and dist > 0:
            row["curve_dist"] = curve_distance(a, b, 0.1)
        (normal if kind else out).append(row)
    return out, normal


def systems(staves, objs):
    """Staves grouped into systems by a vertical ink object at their left edge."""
    if not staves:
        return []
    verts = [o["geom"].bounds for o in objs if o["cls"] in ("bar", "beam", "brace", "stem", "bracket")]
    groups = []
    for s in sorted(staves, key=lambda s: s["top"]):
        if groups:
            p = groups[-1][-1]
            if abs(p["x0"] - s["x0"]) < 3:
                linked = any(b[0] <= s["x0"] + 1.5 and b[2] >= s["x0"] - 6 and b[1] <= p["bottom"] + 0.3 * p["ss"]
                             and b[3] >= s["top"] - 0.3 * s["ss"] for b in verts)
                if linked:
                    groups[-1].append(s)
                    continue
        groups.append([s])
    return groups
