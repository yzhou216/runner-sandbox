# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Ink contacts and staff gaps of a LilyPond Cairo SVG engraving.

Usage: scan_svg.py SVGDIR TABLE OUTDIR

SVGDIR holds the pages, NAME-N.svg or NAME.svg, that LilyPond wrote with
--define-default=backend=cairo --svg and scan.ily, which gives each grob a
color of its own and writes TABLE.  Each glyph is taken from the element
that its <use> names, so two subsets of one font cannot be mixed up.
Writes contacts.tsv (every contact of two grobs), summary.tsv (counts per
class and page, normal contacts left out), and gaps.tsv (gaps between
vertically adjacent staves, in staff spaces).
"""

import math
import os
import re
import sys
import xml.etree.ElementTree as ET
from collections import defaultdict

from shapely import affinity
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import polygonize, unary_union
from shapely.strtree import STRtree
from shapely.validation import make_valid

XLINK = "{http://www.w3.org/1999/xlink}href"
SVGNS = "{http://www.w3.org/2000/svg}"

# Matrix as (a, b, c, d, e, f): x' = a x + c y + e, y' = b x + d y + f
IDENT = (1.0, 0.0, 0.0, 1.0, 0.0, 0.0)


def mul(m, n):
    a, b, c, d, e, f = m
    a2, b2, c2, d2, e2, f2 = n
    return (a * a2 + c * b2, b * a2 + d * b2, a * c2 + c * d2,
            b * c2 + d * d2, a * e2 + c * f2 + e, b * e2 + d * f2 + f)


def parse_transform(s):
    m = IDENT
    if not s:
        return m
    for name, args in re.findall(r"(\w+)\s*\(([^)]*)\)", s):
        v = [float(x) for x in re.split(r"[\s,]+", args.strip()) if x]
        if name == "matrix":
            t = tuple(v)
        elif name == "translate":
            t = (1, 0, 0, 1, v[0], v[1] if len(v) > 1 else 0)
        elif name == "scale":
            t = (v[0], 0, 0, v[1] if len(v) > 1 else v[0], 0, 0)
        elif name == "rotate":
            r = math.radians(v[0])
            t = (math.cos(r), math.sin(r), -math.sin(r), math.cos(r), 0, 0)
            if len(v) == 3:
                t = mul(mul((1, 0, 0, 1, v[1], v[2]), t),
                        (1, 0, 0, 1, -v[1], -v[2]))
        else:
            continue
        m = mul(m, t)
    return m


def apply(m, x, y):
    a, b, c, d, e, f = m
    return (a * x + c * y + e, b * x + d * y + f)


NUM = r"[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?"


def path_rings(d):
    """Subpaths of a path as lists of points, flattened, and whether closed."""
    toks = re.findall(r"[MmLlHhVvCcSsQqTtZzAa]|" + NUM, d)
    rings, cur, closed = [], [], []
    x = y = sx = sy = 0.0
    i, cmd, last_ctrl = 0, None, None

    def num():
        nonlocal i
        v = float(toks[i])
        i += 1
        return v

    def bez(p0, p1, p2, p3, n=8):
        return [((1 - t) ** 3 * p0[0] + 3 * (1 - t) ** 2 * t * p1[0]
                 + 3 * (1 - t) * t * t * p2[0] + t ** 3 * p3[0],
                 (1 - t) ** 3 * p0[1] + 3 * (1 - t) ** 2 * t * p1[1]
                 + 3 * (1 - t) * t * t * p2[1] + t ** 3 * p3[1])
                for t in (k / n for k in range(1, n + 1))]

    while i < len(toks):
        t = toks[i]
        if re.match(r"[A-Za-z]", t):
            cmd = t
            i += 1
            if cmd in "Zz":
                if cur:
                    rings.append((cur, True))
                cur = []
                x, y = sx, sy
                continue
        rel = cmd.islower()
        c = cmd.upper()
        if c == "M":
            nx, ny = num(), num()
            if rel:
                nx, ny = x + nx, y + ny
            if cur:
                rings.append((cur, False))
            cur = [(nx, ny)]
            x, y, sx, sy = nx, ny, nx, ny
            cmd = "l" if rel else "L"
        elif c == "L":
            nx, ny = num(), num()
            if rel:
                nx, ny = x + nx, y + ny
            cur.append((nx, ny))
            x, y = nx, ny
        elif c == "H":
            nx = num()
            x = x + nx if rel else nx
            cur.append((x, y))
        elif c == "V":
            ny = num()
            y = y + ny if rel else ny
            cur.append((x, y))
        elif c in "CS":
            if c == "C":
                p1 = (num(), num())
                if rel:
                    p1 = (x + p1[0], y + p1[1])
            else:
                p1 = (2 * x - last_ctrl[0], 2 * y - last_ctrl[1]) \
                    if last_ctrl else (x, y)
            p2, p3 = (num(), num()), (num(), num())
            if rel:
                p2 = (x + p2[0], y + p2[1])
                p3 = (x + p3[0], y + p3[1])
            if not cur:
                cur = [(x, y)]
            cur.extend(bez((x, y), p1, p2, p3))
            last_ctrl = p2
            x, y = p3
            continue
        elif c in "QT":
            if c == "Q":
                q = (num(), num())
                if rel:
                    q = (x + q[0], y + q[1])
            else:
                q = (2 * x - last_ctrl[0], 2 * y - last_ctrl[1]) \
                    if last_ctrl else (x, y)
            p3 = (num(), num())
            if rel:
                p3 = (x + p3[0], y + p3[1])
            p1 = (x + 2 / 3 * (q[0] - x), y + 2 / 3 * (q[1] - y))
            p2 = (p3[0] + 2 / 3 * (q[0] - p3[0]), p3[1] + 2 / 3 * (q[1] - p3[1]))
            if not cur:
                cur = [(x, y)]
            cur.extend(bez((x, y), p1, p2, p3))
            last_ctrl = q
            x, y = p3
            continue
        elif c == "A":
            # Arcs as straight lines to their ends
            for _ in range(5):
                num()
            nx, ny = num(), num()
            if rel:
                nx, ny = x + nx, y + ny
            cur.append((nx, ny))
            x, y = nx, ny
        last_ctrl = None
    if cur:
        rings.append((cur, False))
    return rings


def winding(pt, ring):
    px, py = pt
    w = 0
    n = len(ring)
    for k in range(n):
        x1, y1 = ring[k]
        x2, y2 = ring[(k + 1) % n]
        if y1 <= py:
            if y2 > py and (x2 - x1) * (py - y1) - (px - x1) * (y2 - y1) > 0:
                w += 1
        elif y2 <= py and (x2 - x1) * (py - y1) - (px - x1) * (y2 - y1) < 0:
            w -= 1
    return w


def fill_geom(rings, evenodd):
    rings = [r for r, _ in rings if len(r) >= 3]
    if not rings:
        return None
    if len(rings) == 1:
        g = make_valid(Polygon(rings[0]))
        return g if not g.is_empty and g.area > 0 else None
    lines = unary_union([LineString(r + [r[0]]) for r in rings])
    faces = []
    for f in polygonize(lines):
        p = f.representative_point()
        w = sum(winding((p.x, p.y), r) for r in rings)
        if (w % 2 == 1) if evenodd else (w != 0):
            faces.append(f)
    if not faces:
        return None
    return unary_union(faces)


def stroke_geom(rings, width, cap, join):
    caps = {"round": 1, "butt": 2, "square": 3}
    joins = {"round": 1, "miter": 2, "bevel": 3}
    out = []
    for r, closed in rings:
        if len(r) == 1:
            r = [r[0], r[0]]
        pts = r + [r[0]] if closed else r
        if len(set(pts)) == 1:
            if caps.get(cap, 2) == 2:
                continue
            out.append(Point(pts[0]).buffer(width / 2))
            continue
        out.append(LineString(pts).buffer(
            width / 2, cap_style=caps.get(cap, 2), join_style=joins.get(join, 2)))
    return unary_union(out) if out else None


def style_of(el, inherited):
    st = dict(inherited)
    for k in ("fill", "stroke", "stroke-width", "fill-rule", "stroke-linecap",
              "stroke-linejoin", "fill-opacity", "stroke-opacity", "opacity"):
        if el.get(k) is not None:
            st[k] = el.get(k)
    for part in (el.get("style") or "").split(";"):
        if ":" in part:
            k, v = part.split(":", 1)
            st[k.strip()] = v.strip()
    return st


SENTFILL, SENTSTROKE = -10, -11


def color_id(c):
    if not c or c == "none":
        return None
    c = c.strip()
    if c == "SENTFILL":
        return SENTFILL
    if c == "SENTSTROKE":
        return SENTSTROKE
    m = re.match(r"rgb\(\s*([^,]+),\s*([^,]+),\s*([^)]+)\)", c)
    if m:
        vals = []
        for v in m.groups():
            v = v.strip()
            vals.append(round(float(v[:-1]) * 2.55) if v.endswith("%")
                        else round(float(v)))
    elif c.startswith("#") and len(c) == 7:
        vals = [int(c[1:3], 16), int(c[3:5], 16), int(c[5:7], 16)]
    elif c.startswith("#") and len(c) == 4:
        vals = [int(ch * 2, 16) for ch in c[1:]]
    elif c == "black":
        vals = [0, 0, 0]
    elif c == "white":
        vals = [255, 255, 255]
    else:
        return -1
    return (vals[0] << 16) | (vals[1] << 8) | vals[2]


class Page:
    def __init__(self, path):
        self.tree = ET.parse(path)
        self.root = self.tree.getroot()
        self.ids = {el.get("id"): el for el in self.root.iter() if el.get("id")}
        self.glyph_cache = {}
        self.ink = defaultdict(list)  # color id -> geometries

    def walk(self, el, m, st, in_defs=False):
        tag = el.tag.replace(SVGNS, "")
        if tag in ("defs", "clipPath", "mask", "symbol", "title", "desc",
                   "metadata", "style", "linearGradient", "radialGradient",
                   "pattern"):
            return
        m = mul(m, parse_transform(el.get("transform")))
        st = style_of(el, st)
        if tag == "use":
            ref = (el.get(XLINK) or el.get("href") or "")[1:]
            target = self.ids.get(ref)
            if target is None:
                return
            x, y = float(el.get("x", 0)), float(el.get("y", 0))
            m2 = mul(m, (1, 0, 0, 1, x, y))
            self.draw_ref(target, ref, m2, st)
            return
        if tag in ("path", "rect", "line", "polyline", "polygon", "circle",
                   "ellipse"):
            self.draw_shape(el, tag, m, st)
        for ch in el:
            self.walk(ch, m, st)

    def draw_ref(self, target, ref, m, st):
        """Glyph or other referenced element, cached in its own coordinates
        with stand-ins for the inherited colors."""
        fill = color_id(st.get("fill", "black"))
        stroke = color_id(st.get("stroke", "none"))
        key = (ref, st.get("fill-rule", "nonzero"), st.get("stroke-width"),
               st.get("stroke-linecap"), st.get("stroke-linejoin"),
               stroke is not None, fill is not None)
        if key not in self.glyph_cache:
            sub = Page.__new__(Page)
            sub.ids = self.ids
            sub.glyph_cache = self.glyph_cache
            sub.ink = defaultdict(list)
            base = dict(st)
            if fill is not None:
                base["fill"] = "SENTFILL"
            if stroke is not None:
                base["stroke"] = "SENTSTROKE"
            tgt_m = parse_transform(target.get("transform"))
            tst = style_of(target, base)
            for ch in target:
                sub.walk(ch, tgt_m, tst)
            if target.tag.replace(SVGNS, "") in ("path", "rect", "polygon"):
                sub.draw_shape(target, target.tag.replace(SVGNS, ""), IDENT, base)
            self.glyph_cache[key] = dict(sub.ink)
        a, b, c, d, e, f = m
        for cid, geoms in self.glyph_cache[key].items():
            real = fill if cid == SENTFILL else stroke if cid == SENTSTROKE else cid
            for g in geoms:
                self.ink[real].append(affinity.affine_transform(g, [a, c, b, d, e, f]))

    def draw_shape(self, el, tag, m, st):
        if tag == "path":
            rings = path_rings(el.get("d", ""))
        elif tag == "rect":
            x, y = float(el.get("x", 0)), float(el.get("y", 0))
            w, h = float(el.get("width", 0)), float(el.get("height", 0))
            rings = [([(x, y), (x + w, y), (x + w, y + h), (x, y + h)], True)]
        elif tag == "line":
            rings = [([(float(el.get("x1", 0)), float(el.get("y1", 0))),
                       (float(el.get("x2", 0)), float(el.get("y2", 0)))], False)]
        elif tag in ("polyline", "polygon"):
            v = [float(t) for t in re.findall(NUM, el.get("points", ""))]
            rings = [(list(zip(v[::2], v[1::2])), tag == "polygon")]
        else:
            cx, cy = float(el.get("cx", 0)), float(el.get("cy", 0))
            rx = float(el.get("r", el.get("rx", 0)))
            ry = float(el.get("r", el.get("ry", 0)))
            rings = [([(cx + rx * math.cos(t * math.pi / 16),
                        cy + ry * math.sin(t * math.pi / 16)) for t in range(32)],
                      True)]
        rings = [([apply(m, x, y) for x, y in r], cl) for r, cl in rings]
        scale = math.sqrt(abs(m[0] * m[3] - m[1] * m[2])) or 1.0
        fill = color_id(st.get("fill", "black"))
        if fill is not None and float(st.get("fill-opacity", 1)) > 0:
            g = fill_geom(rings, st.get("fill-rule", "nonzero") == "evenodd")
            if g is not None:
                self.ink[fill].append(g)
        stroke = color_id(st.get("stroke", "none"))
        if stroke is not None and float(st.get("stroke-opacity", 1)) > 0:
            w = float(re.match(NUM, st.get("stroke-width", "1")).group()) * scale
            g = stroke_geom(rings, w, st.get("stroke-linecap", "butt"),
                            st.get("stroke-linejoin", "miter"))
            if g is not None and not g.is_empty:
                self.ink[stroke].append(g)

    def run(self):
        self.walk(self.root, IDENT, {})
        return {cid: unary_union(gs) for cid, gs in self.ink.items() if gs}


def read_table(path):
    info, px, py = {}, {}, {}
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            p = line.rstrip("\n").split("\t")
            if p[0] == "G" and len(p) >= 5:
                info[int(p[1])] = (p[2], p[3] == "1", p[4])
            elif p[0] == "P" and len(p) >= 4:
                i = int(p[1])
                px.setdefault(i, int(p[2]))
                py.setdefault(i, int(p[3]))
    return info, px, py


# Pairs whose contact is how LilyPond draws them, with the staff lines
STAFF_OK = {"NoteHead", "Stem", "Beam", "Flag", "Accidental",
            "AccidentalCautionary", "Rest", "MultiMeasureRest", "Clef",
            "KeySignature", "KeyCancellation", "TimeSignature", "BarLine",
            "SpanBar", "LedgerLineSpanner", "Slur", "Tie", "PhrasingSlur",
            "Arpeggio", "BreathingSign", "Custos", "StemTremolo", "Script",
            "SystemStartBar", "Fingering", "StringNumber", "TrillPitchHead",
            "TrillPitchAccidental", "CueClef", "CueEndClef", "Glissando",
            "MultiMeasureRestNumber_inside"}


def normal(na, nb, a, b, px, geom_a, geom_b, pt, ss):
    pair = {na, nb}
    if "StaffSymbol" in pair:
        other = nb if na == "StaffSymbol" else na
        return other in STAFF_OK or other == "StaffSymbol"
    if pair == {"NoteHead", "Stem"} or pair == {"NoteHead"}:
        return px.get(a) is not None and px.get(a) == px.get(b)
    if pair == {"Stem", "Flag"}:
        flag, stem = (a, b) if na == "Flag" else (b, a)
        return px.get(flag) == stem
    if pair in ({"Stem", "Beam"}, {"Stem", "StemTremolo"},
                {"BarLine", "SpanBar"}, {"SystemStartBar", "BarLine"},
                {"SystemStartBar", "SpanBar"}, {"LedgerLineSpanner", "NoteHead"},
                {"LedgerLineSpanner", "Stem"}, {"LedgerLineSpanner"}):
        return True
    for curve in ("Slur", "PhrasingSlur", "Tie"):
        if curve in pair and "Stem" in pair:
            cg = geom_a if na == curve else geom_b
            x0, _, x1, _ = cg.bounds
            return min(abs(pt.x - x0), abs(pt.x - x1)) < 1.5 * ss
    return False


def staves_of(geoms, info):
    """Staff instances: (top, bottom, xmin, xmax, staff space, id)."""
    out = []
    for cid, g in geoms.items():
        if info.get(cid, ("",))[0] != "StaffSymbol" or info[cid][1]:
            continue
        parts = list(getattr(g, "geoms", [g]))
        groups = defaultdict(list)
        for p in parts:
            x0, y0, x1, y1 = p.bounds
            if x1 - x0 < 3 * (y1 - y0) + 1:
                continue
            groups[(round(x0), round(x1))].append((y0, y1))
        for (x0, x1), ys in groups.items():
            ys.sort()
            if len(ys) < 2:
                continue
            mids = [(a + b) / 2 for a, b in ys]
            # Split into staves where the spacing jumps
            run = [ys[0]]
            diffs = [mids[k + 1] - mids[k] for k in range(len(mids) - 1)]
            ss = sorted(diffs)[len(diffs) // 2]
            for k in range(1, len(ys)):
                if diffs[k - 1] > 1.5 * ss:
                    if len(run) >= 2:
                        out.append((run[0][0], run[-1][1], x0, x1, ss, cid))
                    run = []
                run.append(ys[k])
            if len(run) >= 2:
                out.append((run[0][0], run[-1][1], x0, x1, ss, cid))
    return out


def main():
    svgdir, table, outdir = sys.argv[1:4]
    os.makedirs(outdir, exist_ok=True)
    info, px, py = read_table(table)

    def pnum(name):
        m = re.search(r"-(\d+)\.svg$", name)
        return int(m.group(1)) if m else 1

    pages = sorted((f for f in os.listdir(svgdir) if f.endswith(".svg")), key=pnum)
    ct = open(os.path.join(outdir, "contacts.tsv"), "w")
    gp = open(os.path.join(outdir, "gaps.tsv"), "w")
    ct.write("page\tnormal\tclass\tidA\tnameA\toriginA\tidB\tnameB\toriginB\t"
             "area\tx\ty\tnearest_head\n")
    gp.write("page\tgap_ss\tupper_id\tlower_id\n")
    summary = defaultdict(lambda: defaultdict(int))
    unknown = set()
    for fname in pages:
        page = pnum(fname)
        geoms = Page(os.path.join(svgdir, fname)).run()
        staves = staves_of(geoms, info)
        ss = sorted(s[4] for s in staves)[len(staves) // 2] if staves else 1.0
        staves.sort()
        for k in range(len(staves) - 1):
            up = staves[k]
            for low in staves[k + 1:]:
                if low[2] < up[3] and up[2] < low[3]:
                    gp.write(f"{page}\t{(low[0] - up[1]) / up[4]:.3f}\t{up[5]}\t{low[5]}\n")
                    break
        heads = [(cid, g) for cid, g in geoms.items()
                 if info.get(cid, ("",))[0] == "NoteHead"]
        htree = STRtree([g for _, g in heads]) if heads else None
        ids = list(geoms)
        tree = STRtree([geoms[i] for i in ids])
        for ia, cid in enumerate(ids):
            ga = geoms[cid]
            for ib in tree.query(ga):
                ib = int(ib)
                if ib <= ia:
                    continue
                cb = ids[ib]
                gb = geoms[cb]
                if not ga.intersects(gb):
                    continue
                na = info.get(cid, ("page" if cid == 0 else "?", False, ""))
                nb = info.get(cb, ("page" if cb == 0 else "?", False, ""))
                for c, n in ((cid, na), (cb, nb)):
                    if n[0] == "?":
                        unknown.add(c)
                inter = ga.intersection(gb)
                pt = inter.representative_point() if not inter.is_empty \
                    else ga.boundary.interpolate(0)
                ok = normal(na[0], nb[0], cid, cb, px, ga, gb, pt, ss)
                tag = lambda n: ("incipit:" if n[1] else "") + n[0]
                cls = " / ".join(sorted((tag(na), tag(nb))))
                near = ""
                if htree is not None:
                    h = heads[int(htree.nearest(pt))][0]
                    near = info[h][2]
                ct.write(f"{page}\t{int(ok)}\t{cls}\t{cid}\t{na[0]}\t{na[2]}\t"
                         f"{cb}\t{nb[0]}\t{nb[2]}\t{inter.area:.4f}\t"
                         f"{pt.x:.2f}\t{pt.y:.2f}\t{near}\n")
                if not ok:
                    summary[cls][page] += 1
    with open(os.path.join(outdir, "summary.tsv"), "w") as f:
        total = 0
        for cls in sorted(summary, key=lambda c: -sum(summary[c].values())):
            n = sum(summary[cls].values())
            total += n
            pl = ", ".join(f"{p} ({c})" if c > 1 else str(p)
                           for p, c in sorted(summary[cls].items()))
            f.write(f"{n}\t{cls}\t{pl}\n")
        f.write(f"{total}\tTOTAL\tpages {len(pages)}\n")
        if unknown:
            f.write(f"0\tunknown colors\t{sorted(unknown)[:20]}\n")
    print(open(os.path.join(outdir, "summary.tsv")).read())


if __name__ == "__main__":
    main()
