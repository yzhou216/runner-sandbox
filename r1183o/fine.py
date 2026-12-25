# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: fine.py PDF PAGE REGION [CLASSES [MAXDIST]]
#
# Measures the pairs of ink objects of page PAGE of PDF (a path, or
# ZIP/MEMBER) in REGION that lie within MAXDIST pt of each other (default
# 0.05), by two independent methods.  REGION is X0,Y0,X1,Y1 in PyMuPDF page
# coordinates (y down), or src=FILE:LINE for the union of the
# point-and-click links of that source line, grown by 15 pt.  CLASSES,
# such as acc,curve, keeps only the pairs of those two classes.
#
#   M1  the objects of geom.py (PyMuPDF, single-precision coordinates)
#       built again with 4000 chords per curve and 256 segments per
#       quarter circle of round caps and joins; shapely gives the shared
#       area and the distance.
#   M2  the content stream of the page parsed again in double precision,
#       glyph outlines from the embedded fonts and paths kept as cubic
#       Bezier segments; the distance between the outlines is computed on
#       the curves themselves by subdivision to 1e-10 pt, less half the
#       line width of a stroked path (round caps and joins; straight butt
#       or square capped strokes as rectangles).  Where the outlines do
#       not cross, a negative M2 value is the depth to which one object
#       enters the stroke of the other; "cross" means the outlines cross.
import sys
import os
import re
import math
import heapq
import zipfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import shapely
from fontTools.pens.basePen import BasePen
import geom


def open_pdf(spec):
    if ".zip/" in spec:
        z, m = spec.split(".zip/", 1)
        with zipfile.ZipFile(z + ".zip") as f:
            return pymupdf.open(stream=f.read(m), filetype="pdf")
    return pymupdf.open(spec)


# Content stream parsing
TOKEN = re.compile(rb"""\s*(?:
    (?P<num>[+-]?(?:\d+\.?\d*|\.\d+))|
    (?P<name>/[^\s/\[\]()<>{}%]*)|
    (?P<str>\()|
    (?P<hex><[0-9A-Fa-f\s]*>)|
    (?P<arr>\[)|(?P<arrend>\])|
    (?P<dict><<)|(?P<dictend>>>)|
    (?P<op>[A-Za-z'"*][A-Za-z0-9'"*]*)|
    (?P<comment>%[^\r\n]*)
    )""", re.X)
ESC = {ord("n"): 10, ord("r"): 13, ord("t"): 9, ord("b"): 8, ord("f"): 12}


def read_string(data, i):
    out, depth = bytearray(), 1
    while i < len(data):
        c = data[i]
        if c == 0x5C:
            n = data[i + 1]
            if n in ESC:
                out.append(ESC[n])
                i += 2
            elif 0x30 <= n <= 0x37:
                j, v = i + 1, 0
                while j < i + 4 and j < len(data) and 0x30 <= data[j] <= 0x37:
                    v = v * 8 + data[j] - 0x30
                    j += 1
                out.append(v & 255)
                i = j
            elif n in (10, 13):
                i += 2
            else:
                out.append(n)
                i += 2
        elif c == 0x28:
            depth += 1
            out.append(c)
            i += 1
        elif c == 0x29:
            depth -= 1
            if depth == 0:
                return bytes(out), i + 1
            out.append(c)
            i += 1
        else:
            out.append(c)
            i += 1
    raise ValueError("unterminated string")


def tokens(data):
    i, stack = 0, []
    while i < len(data):
        m = TOKEN.match(data, i)
        if not m or m.end() == i:
            if data[i:].strip() == b"":
                return
            raise ValueError(f"bad token at {i}: {data[i:i + 20]!r}")
        i = m.end()
        k = m.lastgroup
        if k == "comment":
            continue
        if k == "num":
            v = float(m.group(k))
        elif k == "name":
            v = ("name", m.group(k)[1:].decode("latin1"))
        elif k == "str":
            s, i = read_string(data, i)
            v = ("str", s)
        elif k == "hex":
            h = re.sub(rb"\s", b"", m.group(k)[1:-1])
            if len(h) % 2:
                h += b"0"
            v = ("str", bytes.fromhex(h.decode()))
        elif k == "arr":
            stack.append([])
            continue
        elif k == "arrend":
            v = ("arr", stack.pop())
        elif k in ("dict", "dictend"):
            continue
        else:
            yield ("op", m.group(k).decode())
            continue
        if stack:
            stack[-1].append(v)
        else:
            yield v


def mul(a, b):
    """Matrix A followed by matrix B, in the row vector form of PDF."""
    return (a[0] * b[0] + a[1] * b[2], a[0] * b[1] + a[1] * b[3],
            a[2] * b[0] + a[3] * b[2], a[2] * b[1] + a[3] * b[3],
            a[4] * b[0] + a[5] * b[2] + b[4], a[4] * b[1] + a[5] * b[3] + b[5])


def apply(m, x, y):
    return (m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5])


def font_info(doc, xref):
    """Widths by code of a simple font."""
    obj = doc.xref_object(xref)
    if re.search(r"/Subtype\s*/Type0", obj):
        raise ValueError("Type0 fonts are not handled")
    fc = int(re.search(r"/FirstChar\s+(\d+)", obj).group(1))
    ws = re.search(r"/Widths\s*\[([^\]]*)\]", obj)
    if ws is None:
        ws_txt = doc.xref_object(int(re.search(r"/Widths\s+(\d+)\s+0\s+R", obj).group(1)))
    else:
        ws_txt = ws.group(1)
    vals = [float(v) for v in re.findall(r"[-+]?[\d.]+", ws_txt)]
    return {fc + i: v for i, v in enumerate(vals)}


def parse_page(doc, page):
    """Ink items of PAGE in drawing order, in PyMuPDF page coordinates:
    dicts of kind "path" (subpaths of segments, fill, stroke, half line
    width, cap, points) and of kind "glyph" (font resource name, code,
    matrix from text space to the page)."""
    flip = (1, 0, 0, -1, 0, page.mediabox.y1)
    widths = {name: font_info(doc, xref) for xref, ext, typ, base, name, enc, *rest in doc.get_page_fonts(page.number)}
    gs = dict(ctm=(1, 0, 0, 1, 0, 0), lw=1.0, cap=0, join=0)
    stack, args, items = [], [], []
    path, cur, start = [], None, None
    tm = tlm = (1, 0, 0, 1, 0, 0)
    tf, tfs, tc, tw, th, tl, trise = None, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0

    def dev(x, y):
        return apply(mul(gs["ctm"], flip), x, y)

    def show(s):
        nonlocal tm
        for code in s:
            trm = mul(mul((tfs * th, 0, 0, tfs, 0, trise), tm), mul(gs["ctm"], flip))
            items.append(dict(kind="glyph", font=tf, code=code, trm=trm))
            adv = (widths[tf].get(code, 0.0) / 1000.0 * tfs + tc + (tw if code == 32 else 0.0)) * th
            tm = mul((1, 0, 0, 1, adv, 0), tm)

    for t in tokens(page.read_contents()):
        if not (isinstance(t, tuple) and t[0] == "op"):
            args.append(t)
            continue
        op, a, args = t[1], args, []
        if op == "q":
            stack.append(dict(gs))
        elif op == "Q":
            gs = stack.pop()
        elif op == "cm":
            gs["ctm"] = mul(tuple(a[:6]), gs["ctm"])
        elif op == "w":
            gs["lw"] = a[0]
        elif op == "J":
            gs["cap"] = int(a[0])
        elif op == "j":
            gs["join"] = int(a[0])
        elif op == "m":
            cur = start = dev(a[0], a[1])
            path.append([cur])
        elif op == "l":
            p = dev(a[0], a[1])
            path[-1].append(("l", cur, p))
            cur = p
        elif op == "c":
            p1, p2, p3 = dev(a[0], a[1]), dev(a[2], a[3]), dev(a[4], a[5])
            path[-1].append(("c", cur, p1, p2, p3))
            cur = p3
        elif op == "v":
            p2, p3 = dev(a[0], a[1]), dev(a[2], a[3])
            path[-1].append(("c", cur, cur, p2, p3))
            cur = p3
        elif op == "y":
            p1, p3 = dev(a[0], a[1]), dev(a[2], a[3])
            path[-1].append(("c", cur, p1, p3, p3))
            cur = p3
        elif op == "h":
            if cur != start:
                path[-1].append(("l", cur, start))
            path[-1].append("close")
            cur = start
        elif op == "re":
            x, y, w, h = a[:4]
            ps = [dev(x, y), dev(x + w, y), dev(x + w, y + h), dev(x, y + h)]
            path.append([ps[0]] + [("l", ps[i], ps[(i + 1) % 4]) for i in range(4)] + ["close"])
            cur = start = ps[0]
        elif op in ("f", "F", "f*", "S", "s", "B", "B*", "b", "b*", "n"):
            if op in ("s", "b", "b*"):
                for sp in path:
                    if sp[-1] != "close" and len(sp) > 1:
                        if sp[-1][-1] != sp[0]:
                            sp.append(("l", sp[-1][-1], sp[0]))
                        sp.append("close")
            if op != "n":
                m = mul(gs["ctm"], flip)
                scale = math.sqrt(abs(m[0] * m[3] - m[1] * m[2]))
                pts = [q for sp in path for s in sp[1:] if s != "close" for q in s[1:]] + [sp[0] for sp in path]
                items.append(dict(kind="path", path=path, fill=op not in ("S", "s"),
                                  stroke=op in ("S", "s", "B", "B*", "b", "b*"),
                                  hw=gs["lw"] * scale / 2, cap=gs["cap"], pts=pts))
            path, cur, start = [], None, None
        elif op == "BT":
            tm = tlm = (1, 0, 0, 1, 0, 0)
        elif op == "Tf":
            tf, tfs = a[0][1], a[1]
        elif op == "Tm":
            tm = tlm = tuple(a[:6])
        elif op == "Td":
            tm = tlm = mul((1, 0, 0, 1, a[0], a[1]), tlm)
        elif op == "TD":
            tl = -a[1]
            tm = tlm = mul((1, 0, 0, 1, a[0], a[1]), tlm)
        elif op == "T*":
            tm = tlm = mul((1, 0, 0, 1, 0, -tl), tlm)
        elif op == "TL":
            tl = a[0]
        elif op == "Tc":
            tc = a[0]
        elif op == "Tw":
            tw = a[0]
        elif op == "Tz":
            th = a[0] / 100.0
        elif op == "Ts":
            trise = a[0]
        elif op == "Tj":
            show(a[0][1])
        elif op == "'":
            tm = tlm = mul((1, 0, 0, 1, 0, -tl), tlm)
            show(a[0][1])
        elif op == '"':
            tw, tc = a[0], a[1]
            tm = tlm = mul((1, 0, 0, 1, 0, -tl), tlm)
            show(a[2][1])
        elif op == "TJ":
            for e in a[0][1]:
                if isinstance(e, float):
                    tm = mul((1, 0, 0, 1, -e / 1000.0 * tfs * th, 0), tm)
                else:
                    show(e[1])
        elif op == "Do":
            raise ValueError("form XObjects are not handled")
    return items


class BezPen(BasePen):
    """Contours of a glyph as segments in font units."""

    def __init__(self):
        super().__init__(None)
        self.segs, self.cur, self.start = [], None, None

    def _moveTo(self, p):
        self.cur = self.start = p

    def _lineTo(self, p):
        self.segs.append(("l", self.cur, p))
        self.cur = p

    def _curveToOne(self, a, b, c):
        self.segs.append(("c", self.cur, a, b, c))
        self.cur = c

    def _qCurveToOne(self, a, b):
        p0 = self.cur
        self.segs.append(("c", p0, (p0[0] + 2 / 3 * (a[0] - p0[0]), p0[1] + 2 / 3 * (a[1] - p0[1])),
                          (b[0] + 2 / 3 * (a[0] - b[0]), b[1] + 2 / 3 * (a[1] - b[1])), b))
        self.cur = b

    def _closePath(self):
        if self.cur != self.start:
            self.segs.append(("l", self.cur, self.start))
        self.cur = self.start

    def _endPath(self):
        self._closePath()


def cubic(seg):
    if seg[0] == "l":
        p, q = seg[1], seg[2]
        return (p, (p[0] + (q[0] - p[0]) / 3, p[1] + (q[1] - p[1]) / 3),
                (p[0] + 2 * (q[0] - p[0]) / 3, p[1] + 2 * (q[1] - p[1]) / 3), q)
    return tuple(seg[1:5])


def bbox(c):
    xs = [p[0] for p in c]
    ys = [p[1] for p in c]
    return min(xs), min(ys), max(xs), max(ys)


def box_dist(a, b):
    return math.hypot(max(0.0, a[0] - b[2], b[0] - a[2]), max(0.0, a[1] - b[3], b[1] - a[3]))


def split(c):
    p0, p1, p2, p3 = c
    m = lambda u, v: ((u[0] + v[0]) / 2, (u[1] + v[1]) / 2)
    a, b, d = m(p0, p1), m(p1, p2), m(p2, p3)
    e, f = m(a, b), m(b, d)
    g = m(e, f)
    return (p0, a, e, g), (g, f, d, p3)


def straight(c):
    """Whether cubic C is a straight segment from its first to its last
    point, as cubic() writes a line."""
    (x0, y0), (x1, y1), (x2, y2), (x3, y3) = c
    dx, dy = x3 - x0, y3 - y0
    L2 = dx * dx + dy * dy
    if L2 == 0:
        return False
    return all(abs((x - x0) * dy - (y - y0) * dx) <= 1e-12 * L2 and -1e-12 <= (x - x0) * dx + (y - y0) * dy <= L2 * (1 + 1e-12)
               for x, y in ((x1, y1), (x2, y2)))


def point_seg(p, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    L2 = dx * dx + dy * dy
    t = 0.0 if L2 == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / L2))
    return math.hypot(p[0] - a[0] - t * dx, p[1] - a[1] - t * dy)


def line_dist(a, b, c, d):
    """Exact distance between the segments AB and CD."""
    def orient(p, q, r):
        return (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])
    o1, o2, o3, o4 = orient(a, b, c), orient(a, b, d), orient(c, d, a), orient(c, d, b)
    if o1 * o2 < 0 and o3 * o4 < 0:
        return 0.0
    return min(point_seg(a, c, d), point_seg(b, c, d), point_seg(c, a, b), point_seg(d, a, b))


def in_triangle(p, a, b, c):
    def orient(u, v, w):
        return (v[0] - u[0]) * (w[1] - u[1]) - (v[1] - u[1]) * (w[0] - u[0])
    d1, d2, d3 = orient(a, b, p), orient(b, c, p), orient(c, a, p)
    return not ((d1 < 0 or d2 < 0 or d3 < 0) and (d1 > 0 or d2 > 0 or d3 > 0))


EDGES = [(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)]
TRIANGLES = [(0, 1, 2), (0, 1, 3), (0, 2, 3), (1, 2, 3)]


def hull_dist(P, Q):
    """Distance between the convex hulls of the control points of two
    cubics, a lower bound of the distance between the curves."""
    for p in P:
        if any(in_triangle(p, Q[i], Q[j], Q[k]) for i, j, k in TRIANGLES):
            return 0.0
    for q in Q:
        if any(in_triangle(q, P[i], P[j], P[k]) for i, j, k in TRIANGLES):
            return 0.0
    return min(line_dist(P[i], P[j], Q[k], Q[m]) for i, j in EDGES for k, m in EDGES)


def seg_dist(c1, c2, best):
    """Distance between two cubic segments, exact for two straight ones,
    otherwise by branch and bound on the convex hulls of their control
    points, in which a curve lies, to 1e-9 pt, or a value not below BEST
    when they are farther apart."""
    if straight(c1) and straight(c2):
        return line_dist(c1[0], c1[3], c2[0], c2[3])
    ub = min([best] + [math.dist(c1[i], c2[j]) for i in (0, 3) for j in (0, 3)])
    heap, n = [(box_dist(bbox(c1), bbox(c2)), 0, c1, c2)], 0
    while heap:
        lb, _, a, b = heapq.heappop(heap)
        if lb >= ub - 1e-9:
            break
        ba, bb = bbox(a), bbox(b)
        sa, sb = max(ba[2] - ba[0], ba[3] - ba[1]), max(bb[2] - bb[0], bb[3] - bb[1])
        if max(sa, sb) < 1e-10:
            ub = min(ub, math.dist(a[0], b[0]))
            continue
        for x, y in ([(x, b) for x in split(a)] if sa >= sb else [(a, y) for y in split(b)]):
            ub = min(ub, math.dist(x[0], y[0]), math.dist(x[3], y[3]), math.dist(x[0], y[3]), math.dist(x[3], y[0]))
            if ub < 1e-9:
                # Outlines that cross
                return ub
            lb2 = box_dist(bbox(x), bbox(y))
            if lb2 < ub - 1e-9:
                lb2 = hull_dist(x, y)
            if lb2 < ub - 1e-9:
                n += 1
                heapq.heappush(heap, (lb2, -n, x, y))
        if n > 3_000_000:
            raise RuntimeError("too many subdivisions")
    return ub


def outline(item, font):
    """Boundary of an ink item as cubic segments, and the half line width
    to take off the distance."""
    if item["kind"] == "glyph":
        pen = BezPen()
        font.drawf(font.names[item["gid"]], pen)
        k = font.scale
        return [cubic((s[0], *[apply(item["trm"], p[0] * k, p[1] * k) for p in s[1:]])) for s in pen.segs], 0.0
    hw, segs = item["hw"], []
    if item["stroke"] and not item["fill"] and item["cap"] in (0, 2):
        for sp in item["path"]:
            for s in sp[1:]:
                if s == "close":
                    continue
                if s[0] != "l":
                    raise ValueError("curved butt-capped stroke")
                (x0, y0), (x1, y1) = s[1], s[2]
                L = math.hypot(x1 - x0, y1 - y0)
                if L == 0:
                    continue
                ux, uy = (x1 - x0) / L, (y1 - y0) / L
                nx, ny = -uy * hw, ux * hw
                ex, ey = (ux * hw, uy * hw) if item["cap"] == 2 else (0.0, 0.0)
                a = (x0 - ex + nx, y0 - ey + ny)
                b = (x1 + ex + nx, y1 + ey + ny)
                c = (x1 + ex - nx, y1 + ey - ny)
                d = (x0 - ex - nx, y0 - ey - ny)
                segs += [cubic(("l", a, b)), cubic(("l", b, c)), cubic(("l", c, d)), cubic(("l", d, a))]
        return segs, 0.0
    for sp in item["path"]:
        segs += [cubic(s) for s in sp[1:] if s != "close"]
    return segs, (hw if item["stroke"] else 0.0)


def bez(c, t):
    s = 1 - t
    return (s * s * s * c[0][0] + 3 * s * s * t * c[1][0] + 3 * s * t * t * c[2][0] + t * t * t * c[3][0],
            s * s * s * c[0][1] + 3 * s * s * t * c[1][1] + 3 * s * t * t * c[2][1] + t * t * t * c[3][1])


def inside(p, segs):
    """Whether P lies inside the outline SEGS, by the even-odd rule on
    the outline flattened to 256 chords per segment."""
    n = 0
    for c in segs:
        pts = [bez(c, i / 256) for i in range(257)]
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            if (y0 > p[1]) != (y1 > p[1]) and p[0] < x0 + (p[1] - y0) * (x1 - x0) / (y1 - y0):
                n += 1
    return n % 2 == 1


def filled(item):
    return item["kind"] == "glyph" or item["fill"]


def m2(items_a, items_b, fonts):
    """Least M2 distance over the content stream items of two objects:
    the distance less the half widths, the distance of the outlines, the
    half widths, and whether one outline lies inside the other's fill."""
    best = None
    for ia in items_a:
        for ib in items_b:
            sa, oa = outline(ia, fonts.get(ia.get("fontname")))
            sb, ob = outline(ib, fonts.get(ib.get("fontname")))
            d = math.inf
            boxes = [bbox(c) for c in sb]
            for c1 in sa:
                b1 = bbox(c1)
                for c2, b2 in zip(sb, boxes):
                    if d >= 1e-9 and box_dist(b1, b2) < d:
                        d = min(d, seg_dist(c1, c2, d))
            within = d >= 1e-9 and ((filled(ib) and inside(sa[0][0], sb)) or (filled(ia) and inside(sb[0][0], sa)))
            v = (d - oa - ob, d, oa + ob, within)
            if best is None or v[0] < best[0]:
                best = v
    return best


def drawing_points(d):
    pts = []
    for it in d["items"]:
        if it[0] == "re":
            r = it[1]
            pts += [(r.x0, r.y0), (r.x1, r.y0), (r.x1, r.y1), (r.x0, r.y1)]
        elif it[0] == "qu":
            q = it[1]
            pts += [(p.x, p.y) for p in (q.ul, q.ur, q.ll, q.lr)]
        else:
            pts += [(p.x, p.y) for p in it[1:]]
    return pts


def main():
    spec, pno, region = sys.argv[1], int(sys.argv[2]), sys.argv[3]
    classes = set(sys.argv[4].split(",")) if len(sys.argv) > 4 and sys.argv[4] else None
    maxdist = float(sys.argv[5]) if len(sys.argv) > 5 else 0.05
    doc = open_pdf(spec)
    page = doc[pno - 1]
    if region.startswith("src="):
        want = "-lys/" + region[4:] + ":"
        rects = [l["from"] for l in page.get_links() if want in l.get("uri", "")]
        if not rects:
            print(f"{spec} page {pno}: no link of {region[4:]}")
            return
        r = rects[0]
        for q in rects[1:]:
            r |= q
        box = (r.x0 - 15, r.y0 - 15, r.x1 + 15, r.y1 + 15)
    else:
        box = tuple(float(v) for v in region.split(","))
    print(f"{spec} page {pno} region {tuple(round(v, 3) for v in box)}")
    fc = geom.FontCache(doc)
    pf = fc.page_fonts(page.number)
    objs, staves, ss, erasers, unerased = geom.page_objects(doc, page, pf)
    rb = shapely.box(*box)
    sel = [o for o in objs if o["geom"].intersects(rb)]
    items = parse_page(doc, page)
    names = {name: base.split("+", 1)[-1] for xref, ext, typ, base, name, enc, *rest in doc.get_page_fonts(page.number)}
    chars = [(span["font"], gid, org) for span in page.get_texttrace() for ucs, gid, org, bb in span["chars"]]
    glyphs = [it for it in items if it["kind"] == "glyph"]
    if len(glyphs) != len(chars):
        print(f"warning: {len(glyphs)} glyphs in the stream, {len(chars)} in the trace")
    worst = 0.0
    for it, (fname, gid, org) in zip(glyphs, chars):
        if names[it["font"]] != fname:
            print(f"warning: font {names[it['font']]} in the stream, {fname} in the trace")
        it["gid"], it["fontname"] = gid, fname
        worst = max(worst, math.dist((it["trm"][4], it["trm"][5]), org))
    print(f"glyph origins: largest difference between the stream (double) and the trace (MuPDF) {worst:.6f} pt")
    paths = [it for it in items if it["kind"] == "path"]

    def items_of(o):
        if o["src"][0] == "glyph":
            _, f, gid, ox, oy, *rest = o["src"]
            return [g for g in glyphs if g.get("gid") == gid
                    and math.dist((g["trm"][4], g["trm"][5]), (ox, oy)) < 0.01][:1]
        out = []
        for d in o["src"][1]:
            dp = drawing_points(d)
            r = d["rect"]
            best = None
            for p in paths:
                if not dp or len(p["pts"]) < 2 or ("f" in d["type"]) != p["fill"] or ("s" in d["type"]) != p["stroke"]:
                    continue
                if not (r.x0 - 2 <= p["pts"][0][0] <= r.x1 + 2 and r.y0 - 2 <= p["pts"][0][1] <= r.y1 + 2):
                    continue
                e = max(max(min(math.dist(q, s) for s in p["pts"]) for q in dp),
                        max(min(math.dist(q, s) for s in dp) for q in p["pts"]))
                if e < 0.01 and (best is None or e < best[0]):
                    best = (e, p)
            if best:
                out.append(best[1])
        return out

    for i in range(len(sel)):
        for j in range(i + 1, len(sel)):
            a, b = sel[i], sel[j]
            if classes and {a["cls"], b["cls"]} != classes and not (len(classes) == 1 and a["cls"] == b["cls"] in classes):
                continue
            if a["geom"].distance(b["geom"]) > maxdist:
                continue
            ga, gb = geom.rebuild(a, 4000, 256), geom.rebuild(b, 4000, 256)
            inter = ga.intersection(gb)
            area = 0.0 if inter.is_empty else inter.area
            dist = 0.0 if area > 0 else ga.distance(gb)
            ia, ib = items_of(a), items_of(b)
            if not ia or not ib:
                r2 = f"unmatched ({len(ia)} and {len(ib)} items)"
            else:
                try:
                    v, raw, off, within = m2(ia, ib, pf)
                    if raw < 1e-9:
                        r2 = "cross"
                    elif within:
                        r2 = f"inside, outlines {raw:.7f} pt apart"
                    else:
                        r2 = f"{v:.7f} pt (outlines {raw:.7f} less half widths {off:.7f})"
                except Exception as e:
                    r2 = f"error {e!r}"
            print(f"{a['cls']}:{a['name']} x {b['cls']}:{b['name']}  M1 area {area:.3e} pt2 dist {dist:.7f} pt  M2 {r2}"
                  f"  boxes {tuple(round(v, 3) for v in a['geom'].bounds)} {tuple(round(v, 3) for v in b['geom'].bounds)}")


if __name__ == "__main__":
    main()
