# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Vector geometry of the ink of a LilyPond PDF page: each glyph as the
# polygon of its outline from the embedded font, each path as the polygon
# of its fill and of its stroke, with its width, caps, joins, and dashes,
# less what a later white fill or white glyph covers.  Each object gets a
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

NSEG = 12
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


class FlatPen(BasePen):
    def __init__(self):
        super().__init__(None)
        self.contours, self.pts = [], None

    def _moveTo(self, p):
        self._flush()
        self.pts = [p]

    def _lineTo(self, p):
        self.pts.append(p)

    def _curveToOne(self, a, b, c):
        p0 = self.pts[-1]
        for i in range(1, NSEG + 1):
            t = i / NSEG
            m = 1 - t
            self.pts.append((m * m * m * p0[0] + 3 * m * m * t * a[0] + 3 * m * t * t * b[0] + t * t * t * c[0],
                             m * m * m * p0[1] + 3 * m * m * t * a[1] + 3 * m * t * t * b[1] + t * t * t * c[1]))

    def _qCurveToOne(self, a, b):
        p0 = self.pts[-1]
        for i in range(1, NSEG + 1):
            t = i / NSEG
            m = 1 - t
            self.pts.append((m * m * p0[0] + 2 * m * t * a[0] + t * t * b[0], m * m * p0[1] + 2 * m * t * a[1] + t * t * b[1]))

    def _flush(self):
        if self.pts and len(self.pts) > 2:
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
    return "other"


def flatten_cubic(p, a, b, q):
    return [(((1 - t) ** 3) * p.x + 3 * ((1 - t) ** 2) * t * a.x + 3 * (1 - t) * t * t * b.x + t ** 3 * q.x,
             ((1 - t) ** 3) * p.y + 3 * ((1 - t) ** 2) * t * a.y + 3 * (1 - t) * t * t * b.y + t ** 3 * q.y)
            for t in (i / NSEG for i in range(1, NSEG + 1))]


def subpaths(d):
    """Subpaths of a drawing as (points, closed)."""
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
                cur.extend(flatten_cubic(it[1], it[2], it[3], it[4]))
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


def drawing_geom(d):
    sps = subpaths(d)
    t = d["type"]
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
        w = max(w, 0.1)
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
                                       mitre_limit=10, quad_segs=6))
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


def staff_lines(drawings):
    """Staves of the page as dicts top, bottom, ss, x0, x1, lines."""
    hs = []
    for d in drawings:
        for it in d["items"]:
            if it[0] == "l":
                p, q = it[1], it[2]
                if abs(p.y - q.y) < 0.02 and abs(q.x - p.x) > 40:
                    hs.append((round((p.y + q.y) / 2, 2), min(p.x, q.x), max(p.x, q.x)))
            elif it[0] == "re":
                r = it[1]
                if r.height < 1.2 and r.width > 40:
                    hs.append((round((r.y0 + r.y1) / 2, 2), r.x0, r.x1))
    groups = collections.defaultdict(list)
    for y, x0, x1 in hs:
        groups[(round(x0), round(x1))].append(y)
    staves = []
    for (x0, x1), ys in groups.items():
        ys = sorted(set(ys))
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
                    staves.append(dict(top=hits[0], bottom=hits[4], ss=dd, x0=x0, x1=x1, lines=hits))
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
            y = (p.y + q.y) / 2
        elif it[0] == "re":
            r = it[1]
            if not (r.height < 1.2 and r.width > 40):
                return False
            y = (r.y0 + r.y1) / 2
        else:
            return False
        if not any(abs(y - ly) < 0.1 for s in staves for ly in s["lines"]):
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


def classify_drawing(d, g, staves, ss):
    if is_staff_drawing(d, staves):
        return "staff"
    x0, y0, x1, y1 = g.bounds
    w, h = x1 - x0, y1 - y0
    kinds = {it[0] for it in d["items"]}
    if "s" in d["type"] and parse_dashes(d.get("dashes")):
        return "dashed"
    if w <= 0.45 * ss and h > 0.9 * ss:
        ends = [(s["top"], s["bottom"]) for s in staves]
        top_ok = any(abs(y0 - t) < 0.3 * ss or abs(y0 - b) < 0.3 * ss for t, b in ends)
        bot_ok = any(abs(y1 - t) < 0.3 * ss or abs(y1 - b) < 0.3 * ss for t, b in ends)
        if top_ok and bot_ok and h > 2.5 * ss:
            return "bar"
        return "stem"
    if h <= 0.4 * ss and w > 0.6 * ss and "c" not in kinds:
        cy = (y0 + y1) / 2
        s = staff_for((x0 + x1) / 2, cy, staves, 8 * ss)
        if s and not (s["top"] - 0.2 * ss < cy < s["bottom"] + 0.2 * ss) and w < 6 * ss:
            ref = s["top"] if cy < s["top"] else s["bottom"]
            k = abs(cy - ref) / s["ss"]
            if abs(k - round(k)) < 0.15:
                return "ledger"
        return "hline"
    if "c" in kinds:
        return "curve"
    if d["type"] == "s" and len(d["items"]) == 1 and d["items"][0][0] == "l":
        return "diag"
    if "f" in d["type"] or d.get("closePath") or any(closed and len(pts) >= 4 for pts, closed in subpaths(d)):
        return "beam"
    return "bracket"


def page_objects(doc, page, fonts):
    """Objects of the page: dicts cls, name, geom, seqno, sid, extra."""
    ss_default = 5.0
    drawings = page.get_drawings()
    staves = staff_lines(drawings)
    ss = staves[0]["ss"] if staves else ss_default
    objs, erasers = [], []
    prev = None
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
        pts = item_points(d)
        key = (round(min(p[0] for p in pts), 2), round(min(p[1] for p in pts), 2),
               round(max(p[0] for p in pts), 2), round(max(p[1] for p in pts), 2)) if pts else None
        if prev is not None and prev["key"] == key and d["seqno"] == prev["seqno"] + 1:
            prev["geom"] = valid(prev["geom"].union(g))
            prev["seqno"] = d["seqno"]
            continue
        st = staff_for((g.bounds[0] + g.bounds[2]) / 2, (g.bounds[1] + g.bounds[3]) / 2, staves, 10 * ss)
        cls = classify_drawing(d, g, staves, st["ss"] if st else ss)
        o = dict(cls=cls, name=cls, geom=g, seqno=d["seqno"], sid=None, key=key, items=len(d["items"]))
        objs.append(o)
        prev = o
    # Glyphs
    maxdigit = 0.0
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
            o = dict(cls=cls, name=name, geom=g, seqno=span["seqno"], sid=sid, font=span["font"], size=size)
            glyphs.append(o)
    for o in glyphs:
        if o["cls"] == "digit":
            st = staff_for((o["geom"].bounds[0] + o["geom"].bounds[2]) / 2, (o["geom"].bounds[1] + o["geom"].bounds[3]) / 2, staves, 0)
            h = o["geom"].bounds[3] - o["geom"].bounds[1]
            o["cls"] = "timesig" if st and h > 1.5 * st["ss"] else "fing"
    objs += glyphs
    # Erase what a later white object covers
    if erasers:
        tree = shapely.STRtree([o["geom"] for o in objs])
        for seq, eg in erasers:
            for i in tree.query(eg):
                o = objs[i]
                if o["seqno"] < seq and o["geom"].intersects(eg):
                    o["geom"] = valid(o["geom"].difference(eg))
        objs = [o for o in objs if not o["geom"].is_empty]
    return objs, staves, ss, erasers


NATURAL = set()
for a, bs in {
    "staff": ["head", "acc", "clef", "timesig", "rest", "flag", "stem", "bar", "beam", "curve", "arp", "brtip"],
    "ledger": ["head", "stem", "ledger", "rest"],
    "head": ["head"],
    "stem": ["flag", "beam"],
    "bar": ["bar", "brtip"],
    "timesig": ["timesig"],
    "arp": ["arp"],
    "pedal": ["pedal"],
    "brtip": ["beam"],
    "lyrictie": ["text"],
}.items():
    for b in bs:
        NATURAL.add((a, b))
        NATURAL.add((b, a))


def natural(a, b, contact):
    ca, cb = a["cls"], b["cls"]
    if (ca, cb) in NATURAL:
        return True
    if a["sid"] is not None and a["sid"] == b["sid"]:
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
        if sx <= hx0 + 0.22 * w or sx >= hx1 - 0.22 * w:
            return True
    if ca == "diag" and cb == "diag":
        ea = a["geom"].bounds
        eb = b["geom"].bounds
        cx, cy = contact
        near = lambda bb: min(math.hypot(cx - x, cy - y) for x in (bb[0], bb[2]) for y in (bb[1], bb[3])) < 1.5
        if near(ea) and near(eb):
            return True
    return False


def contacts(objs, tol):
    geoms = [o["geom"] for o in objs]
    if not geoms:
        return []
    tree = shapely.STRtree(geoms)
    left, right = tree.query(geoms, predicate="dwithin", distance=tol)
    out = []
    for i, j in zip(left.tolist(), right.tolist()):
        if i >= j:
            continue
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
        if natural(a, b, center):
            continue
        if (a["cls"], a["name"]) > (b["cls"], b["name"]):
            a, b, ga, gb = b, a, gb, ga
        out.append(dict(a=a, b=b, area=area, dist=dist, reg=reg, center=center))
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
