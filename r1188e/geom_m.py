# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Vector geometry of the ink of a LilyPond PDF page: each glyph as the
# polygon of its outline from the embedded font, each path as the polygon
# of its fill and of its stroke, with its width, caps, joins, and dashes,
# less what a later white fill or white glyph covers, and also as drawn,
# before such a cover.  Each object gets a
# class from its glyph name or from its shape and the staves of the page.
import io
import math
import collections
import numpy as np
import pymupdf
import shapely
from shapely.geometry import Polygon, LineString, MultiPolygon, box
from shapely.ops import unary_union, substring
from shapely.validation import make_valid
from fontTools.cffLib import CFFFontSet
from fontTools.ttLib import TTFont
from fontTools.pens.basePen import BasePen

NSEG = 24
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


# Fine flattening: the largest distance, in points, between a curve and
# the chords that stand for it, by Wang's formula
FINE_TOL = 2e-6
FINE_QUAD_SEGS = 160


def wang(pts, scale, tol):
    """Number of chords that keep a Bezier curve with control points PTS,
    in units that SCALE turns into points, within TOL of its chords."""
    d = len(pts) - 1
    if d < 2:
        return 1
    m = max(math.hypot(pts[i][0] - 2 * pts[i + 1][0] + pts[i + 2][0], pts[i][1] - 2 * pts[i + 1][1] + pts[i + 2][1])
            for i in range(d - 1))
    return max(1, int(math.ceil(math.sqrt(d * (d - 1) / 8 * m * scale / tol))))


class FlatPen(BasePen):
    def __init__(self, nseg=None):
        super().__init__(None)
        self.contours, self.pts = [], None
        self.nseg = nseg or (lambda pts: NSEG)
        self.segs, self.cur = [], None

    def _moveTo(self, p):
        self._flush()
        self.pts = [p]
        self.cur = []

    def _lineTo(self, p):
        self.cur.append(("L", self.pts[-1], p))
        self.pts.append(p)

    def _curveToOne(self, a, b, c):
        p0 = self.pts[-1]
        self.cur.append(("C", p0, a, b, c))
        n = self.nseg((p0, a, b, c))
        for i in range(1, n + 1):
            t = i / n
            m = 1 - t
            self.pts.append((m * m * m * p0[0] + 3 * m * m * t * a[0] + 3 * m * t * t * b[0] + t * t * t * c[0],
                             m * m * m * p0[1] + 3 * m * m * t * a[1] + 3 * m * t * t * b[1] + t * t * t * c[1]))

    def _qCurveToOne(self, a, b):
        p0 = self.pts[-1]
        self.cur.append(("Q", p0, a, b))
        n = self.nseg((p0, a, b))
        for i in range(1, n + 1):
            t = i / n
            m = 1 - t
            self.pts.append((m * m * p0[0] + 2 * m * t * a[0] + t * t * b[0], m * m * p0[1] + 2 * m * t * a[1] + t * t * b[1]))

    def _flush(self):
        if self.pts and len(self.pts) > 2:
            self.contours.append(np.array(self.pts, float))
            if self.cur is not None:
                if math.hypot(self.pts[0][0] - self.pts[-1][0], self.pts[0][1] - self.pts[-1][1]) > 0:
                    self.cur.append(("L", self.pts[-1], self.pts[0]))
                self.segs.append(self.cur)
        self.pts = None
        self.cur = None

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

    def fine_outline(self, gid, k):
        """Contours of glyph GID flattened within FINE_TOL at scale K, and
        its exact segments in font units."""
        key = ("fine", gid, round(k, 9))
        if key not in self.cache:
            name = self.names[gid] if 0 <= gid < len(self.names) else f"gid{gid}"
            pen = FlatPen(lambda pts: wang(pts, k, FINE_TOL))
            try:
                self.drawf(name, pen)
                pen._flush()
            except Exception:
                pen.contours, pen.segs = [], []
            self.cache[key] = (name, pen.contours, pen.segs)
        return self.cache[key]

    def outline(self, gid):
        if gid not in self.cache:
            name = self.names[gid] if 0 <= gid < len(self.names) else f"gid{gid}"
            pen = FlatPen()
            try:
                self.drawf(name, pen)
                pen._flush()
            except Exception:
                pen.contours = []
            self.cache[gid] = (name, pen.contours)
        return self.cache[gid]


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
            if self.byxref[xref] is not None:
                out.setdefault(base.split("+", 1)[-1], []).append(self.byxref[xref])
        return out


def agl_char(name):
    try:
        from fontTools.agl import toUnicode
        return toUnicode(name)
    except Exception:
        return ""


def span_font(cands, span):
    """Font of SPAN among the subsets CANDS of one font name: Ghostscript
    writes several subsets of one font, with one name in the text trace,
    so take the subset whose glyph names give the characters of the span."""
    if not cands:
        return None
    if len(cands) == 1:
        return cands[0]
    def score(f):
        n = 0
        for ucs, gid, _, _ in span["chars"]:
            if 0 <= gid < len(f.names) and agl_char(f.names[gid]) == chr(ucs):
                n += 1
        return n
    return max(cands, key=score)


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


def flatten_cubic(p, a, b, q, fine=False):
    n = wang(((p.x, p.y), (a.x, a.y), (b.x, b.y), (q.x, q.y)), 1.0, FINE_TOL) if fine else NSEG
    return [(((1 - t) ** 3) * p.x + 3 * ((1 - t) ** 2) * t * a.x + 3 * (1 - t) * t * t * b.x + t ** 3 * q.x,
             ((1 - t) ** 3) * p.y + 3 * ((1 - t) ** 2) * t * a.y + 3 * (1 - t) * t * t * b.y + t ** 3 * q.y)
            for t in (i / n for i in range(1, n + 1))]


def subpaths(d, fine=False, segs=None):
    """Subpaths of a drawing as (points, closed).  With SEGS, a list, the
    exact segments of each subpath go to it as lists of ("L", p, q) and
    ("C", p, a, b, q) in points."""
    out, cur = [], None
    curseg = []

    def close_cur():
        nonlocal cur, curseg
        if cur:
            out.append([cur, False])
            if segs is not None:
                segs.append(curseg)
        cur = None
        curseg = []

    for it in d["items"]:
        k = it[0]
        if k in ("l", "c"):
            p = it[1]
            if cur is None or math.hypot(cur[-1][0] - p.x, cur[-1][1] - p.y) > 1e-3:
                close_cur()
                cur = [(p.x, p.y)]
            if k == "l":
                curseg.append(("L", cur[-1], (it[2].x, it[2].y)))
                cur.append((it[2].x, it[2].y))
            else:
                curseg.append(("C", cur[-1], (it[2].x, it[2].y), (it[3].x, it[3].y), (it[4].x, it[4].y)))
                cur.extend(flatten_cubic(it[1], it[2], it[3], it[4], fine))
        elif k == "re":
            close_cur()
            r = it[1]
            pts = [(r.x0, r.y0), (r.x1, r.y0), (r.x1, r.y1), (r.x0, r.y1), (r.x0, r.y0)]
            out.append([pts, True])
            if segs is not None:
                segs.append([("L", pts[i], pts[i + 1]) for i in range(4)])
        elif k == "qu":
            close_cur()
            q = it[1]
            pts = [(p.x, p.y) for p in (q.ul, q.ur, q.lr, q.ll, q.ul)]
            out.append([pts, True])
            if segs is not None:
                segs.append([("L", pts[i], pts[i + 1]) for i in range(4)])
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


def drawing_geom(d, fine=False, prims=None):
    """Ink of drawing D.  With PRIMS, a list, its exact segments go to it
    as (segment, offset): offset 0 for the outline of a fill, half the
    width for the centre line of a stroke."""
    segs = []
    sps = subpaths(d, fine, segs)
    t = d["type"]
    if prims is not None and "f" in t:
        for (pts, closed), sl in zip(sps, segs):
            for sg in sl:
                prims.append((sg, 0.0))
            if pts[0] != pts[-1]:
                prims.append((("L", pts[-1], pts[0]), 0.0))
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
        w = d.get("width") or 0.0
        w = (w if w > 0 else 1e-4) if fine else max(w, 0.1)
        lc = d.get("lineCap") or (0,)
        lc = int(lc[0] if isinstance(lc, (tuple, list)) else lc)
        lj = int(d.get("lineJoin") or 0)
        dashes = parse_dashes(d.get("dashes"))
        if prims is not None and not dashes:
            for (pts, closed), sl in zip(sps, segs):
                if closed and pts[0] != pts[-1]:
                    sl = sl + [("L", pts[-1], pts[0])]
                for sg in sl:
                    if sg[0] == "L" and lc != 1 and not closed:
                        # A straight stroke with butt or square caps is a
                        # rectangle, lengthened by half the width for
                        # square caps
                        (x0, y0), (x1, y1) = sg[1], sg[2]
                        L = math.hypot(x1 - x0, y1 - y0)
                        if L > 0:
                            ux, uy = (x1 - x0) / L, (y1 - y0) / L
                            e = w / 2 if lc == 2 else 0.0
                            ax, ay = x0 - ux * e, y0 - uy * e
                            bx, by = x1 + ux * e, y1 + uy * e
                            nx, ny = -uy * w / 2, ux * w / 2
                            q = [(ax + nx, ay + ny), (bx + nx, by + ny), (bx - nx, by - ny), (ax - nx, ay - ny)]
                            for i in range(4):
                                prims.append((("L", q[i], q[(i + 1) % 4]), 0.0))
                            continue
                    prims.append((sg, w / 2))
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
                                       mitre_limit=10, quad_segs=FINE_QUAD_SEGS if fine else 6))
    parts = [polygonal(p) for p in parts if p is not None and not p.is_empty]
    return valid(unary_union(parts)) if parts else EMPTY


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
    for x0, x1, raw_ys in groups:
        ys = sorted(set(round(y, 3) for y in raw_ys))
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
                    # Unrounded line positions, the mean of the segments
                    # of each line
                    ex = [float(np.mean([v for v in raw_ys if abs(v - h) < 0.0006])) for h in hits]
                    staves.append(dict(top=ex[0], bottom=ex[4], ss=(ex[4] - ex[0]) / 4, x0=x0, x1=x1, lines=ex))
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
    """True when every item is a vertical line or a rectangle taller than wide."""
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
    """True when the path of a vertical object runs from the top or bottom
    line of a staff to another such line, to its middle or its outer edge,
    as LilyPond 2.26 draws bar lines and span bars."""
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
                    # LilyPond 2.26 draws a ledger line as a box with
                    # rounded corners, a fill and a stroke; a single
                    # stroked line here is a bracket or spanner arm
                    if dtype == "s" and len(items) == 1 and items[0][0] == "l":
                        return "tarm"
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
    """Objects of the page: dicts cls, name, geom, seqno, sid, extra."""
    ss_default = 5.0
    drawings = page.get_drawings()
    staves = staff_lines(drawings)
    ss = staves[0]["ss"] if staves else ss_default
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
    # Glyphs
    maxdigit = 0.0
    glyphs = []
    for sid, span in enumerate(page.get_texttrace()):
        if span.get("type") == 3 or span.get("opacity", 1) == 0:
            continue
        f = span_font(fonts.get(span["font"]), span)
        if f is None:
            continue
        size = span["size"]
        dx, dy = span["dir"]
        k = f.scale * size
        is_w = white(span.get("color"))
        lw = span.get("linewidth") or 0.0
        for ucs, gid, (ox, oy), bbox in span["chars"]:
            name, contours = f.outline(gid)
            g = EMPTY
            for c in contours:
                x = ox + k * (c[:, 0] * dx + c[:, 1] * dy)
                y = oy + k * (c[:, 0] * dy - c[:, 1] * dx)
                p = valid(Polygon(np.column_stack([x, y])))
                if not p.is_empty:
                    g = valid(g.symmetric_difference(p))
            if span.get("type") in (1, 2) and lw > 0:
                g = valid(g.buffer(lw / 2))
            if g.is_empty:
                continue
            if is_w:
                erasers.append((span["seqno"], g))
                continue
            cls = glyph_class(span["font"], name)
            o = dict(cls=cls, name=name, geom=g, seqno=span["seqno"], sid=sid, font=span["font"], size=size,
                     base=oy if abs(dy) < 1e-6 else None,
                     src=("g", f, gid, ox, oy, k, dx, dy, lw if span.get("type") in (1, 2) else 0.0))
            glyphs.append(o)
    for o in glyphs:
        if o["cls"] == "digit":
            st = staff_for((o["geom"].bounds[0] + o["geom"].bounds[2]) / 2, (o["geom"].bounds[1] + o["geom"].bounds[3]) / 2, staves, 0)
            h = o["geom"].bounds[3] - o["geom"].bounds[1]
            o["cls"] = "timesig" if st and h > 1.5 * st["ss"] else "fing"
    objs += glyphs
    for i, o in enumerate(objs):
        o["erasers"] = []
        o["oid"] = i
    # Objects as drawn, before any white object covers them
    unerased = [dict(o, erasers=[]) for o in objs]
    # Erase what a later white object covers
    if erasers:
        tree = shapely.STRtree([o["geom"] for o in objs])
        for seq, eg in erasers:
            for i in tree.query(eg):
                o = objs[i]
                if o["seqno"] < seq and o["geom"].intersects(eg):
                    o["geom"] = valid(o["geom"].difference(eg))
                    o["erasers"].append(eg)
        objs = [o for o in objs if not o["geom"].is_empty]
    return objs, staves, ss, erasers, unerased


NATURAL = set()
for a, bs in {
    "staff": ["head", "acc", "clef", "timesig", "rest", "flag", "stem", "bar", "beam", "curve", "arp", "brtip"],
    "ledger": ["head", "stem", "ledger", "rest"],
    "stem": ["flag", "beam"],
    "bar": ["bar", "brtip", "curve", "dashed"],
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


def natural(a, b, contact, shared_stem=False, region=None, staves=None):
    ca, cb = a["cls"], b["cls"]
    # A flag on a note head is reported even on its own stem; contacts()
    # marks that case.
    if (ca, cb) in NATURAL:
        return True
    if a["sid"] is not None and a["sid"] == b["sid"] and ca == cb and ca in SPAN_WORDS:
        # Letters or digits of one word, such as "cresc.", "ppp", or "12".
        # LilyPond 2.26 also writes the glyphs of different grobs in one
        # span, such as a rest and a note head, so other classes count.
        return True
    if ca == "text" and cb == "text" and a.get("base") is not None and b.get("base") is not None \
            and abs(a["base"] - b["base"]) < 0.1 * max(a["size"], b["size"]):
        return True
    if {ca, cb} == {"script", "arp"}:
        n = a["name"] if ca == "script" else b["name"]
        if "trill" in n:
            return True
    if ca == "flag" and cb == "flag" and ("grace" in a["name"] or "grace" in b["name"]):
        return True
    if {ca, cb} == {"head", "stem"}:
        h, s = (a, b) if ca == "head" else (b, a)
        hx0, hy0, hx1, hy1 = h["geom"].bounds
        sx0, sy0, sx1, sy1 = s["geom"].bounds
        w = hx1 - hx0
        sx = (sx0 + sx1) / 2
        # A stem at the edge of a note head that it ends on; a stem that
        # passes the head, as in a chord or another voice, is reported
        h_ = hy1 - hy0
        ends = (hy0 - 0.25 * h_ <= sy0 <= hy1 + 0.25 * h_) or (hy0 - 0.25 * h_ <= sy1 <= hy1 + 0.25 * h_)
        if (sx <= hx0 + 0.22 * w or sx >= hx1 - 0.22 * w) and ends:
            return True
    if ca in LINES and cb in LINES:
        # Lines joined at their ends, such as the two lines of a hairpin
        # or the sides of a box
        ea = a["geom"].bounds
        eb = b["geom"].bounds
        rx0, ry0, rx1, ry1 = region
        dist = lambda x, y: math.hypot(max(rx0 - x, 0, x - rx1), max(ry0 - y, 0, y - ry1))
        near = lambda bb: min(dist(x, y) for x in (bb[0], bb[2]) for y in (bb[1], bb[3])) < 1.0
        if near(ea) and near(eb):
            return True
    if {ca, cb} == {"curve", "stem"}:
        # A slur or tie that ends at a stem
        c = a if ca == "curve" else b
        bx0, _, bx1, _ = c["geom"].bounds
        if min(abs(contact[0] - bx0), abs(contact[0] - bx1)) < 3.0:
            return True
    # The number of a transposing clef on its clef is reported, as
    # clef/fing or clef/text, and told apart afterwards
    if ca == "acc" and cb == "acc" and a["name"] == b["name"] and all(
            abs(u - v) < 0.3 for u, v in zip(a["geom"].bounds, b["geom"].bounds)):
        # The same accidental printed twice at one place
        return True
    # Digits on staff lines are all reported, with the line and whether
    # the digit lies wholly inside the staff, and told apart afterwards:
    # a tuplet number on an outer line counts, one wholly inside the
    # staff on inner lines only does not.
    return False


def transform_seg(sg, ox, oy, k, dx, dy):
    f = lambda p: (ox + k * (p[0] * dx + p[1] * dy), oy + k * (p[0] * dy - p[1] * dx))
    return (sg[0],) + tuple(f(p) for p in sg[1:])


def fine(o):
    """Geometry of object O flattened within FINE_TOL, and its exact
    segments with their offsets, cached in O."""
    if "fine" in o:
        return o["fine"]
    src = o.get("src")
    prims = []
    if src is None:
        g = o["geom"]
    elif src[0] == "d":
        parts = [drawing_geom(d, True, prims) for d in src[1]]
        g = valid(unary_union(parts)) if parts else EMPTY
    else:
        _, f, gid, ox, oy, k, dx, dy, lw = src
        name, contours, segs = f.fine_outline(gid, k)
        g = EMPTY
        for c in contours:
            x = ox + k * (c[:, 0] * dx + c[:, 1] * dy)
            y = oy + k * (c[:, 0] * dy - c[:, 1] * dx)
            p = valid(Polygon(np.column_stack([x, y])))
            if not p.is_empty:
                g = valid(g.symmetric_difference(p))
        if lw > 0:
            g = valid(g.buffer(lw / 2, quad_segs=FINE_QUAD_SEGS))
        for sl in segs:
            for sg in sl:
                prims.append((transform_seg(sg, ox, oy, k, dx, dy), lw / 2))
    for eg in o.get("erasers", []):
        g = valid(g.difference(eg))
    o["fine"] = (g, prims)
    return o["fine"]


def seg_point(sg, t):
    if sg[0] == "L":
        p, q = sg[1], sg[2]
        return (p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t)
    if sg[0] == "Q":
        p, a, q = sg[1:]
        m = 1 - t
        return (m * m * p[0] + 2 * m * t * a[0] + t * t * q[0], m * m * p[1] + 2 * m * t * a[1] + t * t * q[1])
    p, a, b, q = sg[1:]
    m = 1 - t
    return (m ** 3 * p[0] + 3 * m * m * t * a[0] + 3 * m * t * t * b[0] + t ** 3 * q[0],
            m ** 3 * p[1] + 3 * m * m * t * a[1] + 3 * m * t * t * b[1] + t ** 3 * q[1])


def seg_box(sg):
    xs = [p[0] for p in sg[1:]]
    ys = [p[1] for p in sg[1:]]
    return min(xs), min(ys), max(xs), max(ys)


def curve_distance(sa, sb):
    """Least distance between the exact segments SA and SB: a sampling of
    both, then alternating golden-section searches on the parameters."""
    n = 400
    pa = np.array([seg_point(sa, i / n) for i in range(n + 1)])
    pb = np.array([seg_point(sb, i / n) for i in range(n + 1)])
    d2 = ((pa[:, None, :] - pb[None, :, :]) ** 2).sum(axis=2)
    i, j = np.unravel_index(np.argmin(d2), d2.shape)
    t, u = i / n, j / n
    dist = lambda t, u: math.dist(seg_point(sa, t), seg_point(sb, u))
    g = (math.sqrt(5) - 1) / 2

    def golden(fn, lo, hi):
        lo, hi = max(lo, 0.0), min(hi, 1.0)
        c, d = hi - g * (hi - lo), lo + g * (hi - lo)
        fc, fd = fn(c), fn(d)
        for _ in range(80):
            if fc < fd:
                hi, d, fd = d, c, fc
                c = hi - g * (hi - lo)
                fc = fn(c)
            else:
                lo, c, fc = c, d, fd
                d = lo + g * (hi - lo)
                fd = fn(d)
        return (lo + hi) / 2

    w = 1.0 / n
    for _ in range(60):
        t2 = golden(lambda x: dist(x, u), t - w, t + w)
        u2 = golden(lambda y: dist(t2, y), u - w, u + w)
        done = abs(t2 - t) < 1e-12 and abs(u2 - u) < 1e-12
        t, u = t2, u2
        if done:
            break
    return dist(t, u)


def exact_distance(a, b, line):
    """Second measure of a small gap between objects A and B: the least
    distance between their exact segments near the shortest line LINE of
    the fine polygons, less the half widths of strokes."""
    ga, pa = fine(a)
    gb, pb = fine(b)
    (x0, y0), (x1, y1) = line.coords
    near = lambda prims, x, y: [(sg, off) for sg, off in prims
                                if seg_box(sg)[0] - off - 0.3 <= x <= seg_box(sg)[2] + off + 0.3
                                and seg_box(sg)[1] - off - 0.3 <= y <= seg_box(sg)[3] + off + 0.3]
    na, nb = near(pa, x0, y0), near(pb, x1, y1)
    if not na or not nb:
        return None
    return min(curve_distance(sa, sb) - oa - ob for sa, oa in na for sb, ob in nb)


def fine_contact(a, b):
    """Area and distance of objects A and B from their fine geometry, and
    a second distance for a gap under 0.01 pt."""
    ga, _ = fine(a)
    gb, _ = fine(b)
    inter = ga.intersection(gb)
    area = inter.area if not inter.is_empty else 0.0
    if area > 0:
        return area, 0.0, None
    dist = ga.distance(gb)
    second = None
    if 0 < dist < 0.01:
        try:
            second = exact_distance(a, b, shapely.shortest_line(ga, gb))
        except Exception:
            second = None
    return 0.0, dist, second


def contacts(objs, tol, staves=None, keep=None, near=None):
    """Contacts of OBJS within TOL that are not natural.  With KEEP, a
    list, the natural contacts of a curve with a staff line go to KEEP,
    for the ties and slurs that touch a staff line."""
    geoms = [o["geom"] for o in objs]
    if not geoms:
        return []
    tree = shapely.STRtree(geoms)
    left, right = tree.query(geoms, predicate="dwithin", distance=tol)
    pairs = [(i, j) for i, j in zip(left.tolist(), right.tolist()) if i < j]
    stems = collections.defaultdict(set)
    for i, j in pairs:
        if objs[i]["cls"] == "stem":
            stems[j].add(i)
        if objs[j]["cls"] == "stem":
            stems[i].add(j)
    out = []
    for i, j in pairs:
        a, b = objs[i], objs[j]
        ga, gb = geoms[i], geoms[j]
        inter = ga.intersection(gb)
        area = inter.area if not inter.is_empty else 0.0
        if area > 0:
            reg = inter.bounds
            dist = 0.0
        else:
            dist = ga.distance(gb)
            if dist > tol:
                continue
            sl = shapely.shortest_line(ga, gb)
            reg = sl.bounds
        center = ((reg[0] + reg[2]) / 2, (reg[1] + reg[3]) / 2)
        if natural(a, b, center, bool(stems[i] & stems[j]), reg, staves):
            if keep is not None and {a["cls"], b["cls"]} == {"curve", "staff"}:
                if a["cls"] == "staff":
                    a, b, ga, gb = b, a, gb, ga
                keep.append(dict(a=a, b=b, area=area, dist=dist, reg=reg, center=center))
            continue
        if (a["cls"], a["name"]) > (b["cls"], b["name"]):
            a, b, ga, gb = b, a, gb, ga
        if area > 0.01:
            farea, fdist, second = area, 0.0, None
        else:
            farea, fdist, second = fine_contact(a, b)
        c = dict(a=a, b=b, area=area, dist=dist, reg=reg, center=center, farea=farea, fdist=fdist, second=second,
                 ownstem=bool(stems[i] & stems[j]))
        if farea > 0 or fdist == 0:
            out.append(c)
        elif near is not None:
            near.append(c)
    return out


def systems(staves, objs):
    """Staves grouped into systems by a vertical ink object at their left edge."""
    if not staves:
        return []
    verts = [o["geom"].bounds for o in objs if o["cls"] in ("bar", "beam", "brace", "stem")]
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
