# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Ink contacts between grobs in the colored PDFs of one LilyPond run.

Usage: scan.py OUT SIDE

SIDE is a directory of wrap.sh: the colored PDFs, grobs.tsv, and real-*.pdf.
Each PDF object (path or glyph) is turned into its exact outline with
shapely: glyphs from the outlines of the embedded fonts, paths filled or
stroked with their width, caps, and joins, curves flattened to 16
segments.  Two objects of different grobs are in contact when their
outlines intersect, which includes a distance of 0; there is no area
threshold.  The color of an object gives the serial of its grob.

Writes OUT, tab-separated:
  L  PDF  same|differs|missing  detail       layout against the plain PDF
  P  PDF  PAGE  W  H                          page size
  C  PDF  PAGE  AREA  X0 Y0 X1 Y1  KINDS  A... AX0 AY0 AX1 AY1  B... BX0..
                                               contact, with the fields of
                                               grobs.tsv of each grob and the
                                               extent of its ink on the page
  E  PDF  PAGE  X0 Y0 X1 Y1  A...             ink of a grob past the page
  S  PDF  PAGE  X0 Y0 X1 Y1  A...             extent of a StaffSymbol
  U  PDF  PAGE  COUNT                         objects with unknown serials
  F  PDF  PAGE  EXACT UNIQUE UNRESOLVED CHECKED MISMATCH MULTI NAMES
                                              font resolution of the text
                                              spans: by full subset name,
                                              by a base name with one
                                              subset, or not at all (a box);
                                              glyphs whose advance width
                                              differs from MuPDF's; base
                                              names with several subsets
"""
import collections
import glob
import io
import os
import sys

import numpy as np
import pymupdf

# Keep the subset tag in the font names of text, so that two subsets of one
# font on a page resolve to their own glyphs
pymupdf.TOOLS.set_subset_fontnames(True)
import shapely
import shapely.affinity
from fontTools.cffLib import CFFFontSet
from fontTools.pens.basePen import BasePen
from fontTools.ttLib import TTFont

NSEG = 16


def bezier(p0, p1, p2, p3, n=NSEG):
    t = np.linspace(0.0, 1.0, n + 1)[:, None]
    a = np.array(p0, float); b = np.array(p1, float); c = np.array(p2, float); d = np.array(p3, float)
    pts = ((1 - t) ** 3) * a + 3 * ((1 - t) ** 2) * t * b + 3 * (1 - t) * (t ** 2) * c + (t ** 3) * d
    return [tuple(p) for p in pts]


class RingPen(BasePen):
    def __init__(self):
        super().__init__(None)
        self.rings = []
        self.cur = []

    def _moveTo(self, pt):
        self.cur = [pt]

    def _lineTo(self, pt):
        self.cur.append(pt)

    def _curveToOne(self, a, b, c):
        self.cur.extend(bezier(self.cur[-1], a, b, c)[1:])

    def _qCurveToOne(self, a, b):
        p0 = self.cur[-1]
        c1 = (p0[0] + (a[0] - p0[0]) * 2 / 3, p0[1] + (a[1] - p0[1]) * 2 / 3)
        c2 = (b[0] + (a[0] - b[0]) * 2 / 3, b[1] + (a[1] - b[1]) * 2 / 3)
        self.cur.extend(bezier(p0, c1, c2, b)[1:])

    def _closePath(self):
        if len(self.cur) >= 3:
            self.rings.append(self.cur)
        self.cur = []

    _endPath = _closePath


def rings_to_geom(rings):
    """Nonzero fill of glyph contours: the contours of the orientation of
    the largest one, less those of the other orientation."""
    polys = []
    for r in rings:
        if len(r) < 3:
            continue
        p = shapely.Polygon(r)
        xs = np.array([q[0] for q in r]); ys = np.array([q[1] for q in r])
        area = 0.5 * float(np.dot(xs, np.roll(ys, -1)) - np.dot(np.roll(xs, -1), ys))
        polys.append((area, shapely.make_valid(p)))
    if not polys:
        # No contours, as in a space: an empty shape, not a failure
        return shapely.Polygon()
    outer_sign = np.sign(max(polys, key=lambda x: abs(x[0]))[0]) or 1.0
    pos = [g for a, g in polys if np.sign(a) == outer_sign]
    neg = [g for a, g in polys if np.sign(a) != outer_sign]
    geom = shapely.union_all(pos)
    if neg:
        geom = shapely.difference(geom, shapely.union_all(neg))
    return geom


class Font:
    def __init__(self, buf, ext):
        self.cache = {}
        self.wcache = {}
        if ext == "cff":
            cff = CFFFontSet(); cff.decompile(io.BytesIO(buf), None)
            top = cff[cff.fontNames[0]]
            cs = top.CharStrings
            self.names = list(top.charset)
            self.scale = top.FontMatrix[0]
            self.draw = lambda n, pen: cs[n].draw(pen)

            def width(n):
                c = cs[n]
                c.decompile()
                return getattr(c, "width", None)
            self.width = width
        else:
            tt = TTFont(io.BytesIO(buf)); gs = tt.getGlyphSet()
            self.names = tt.getGlyphOrder()
            self.scale = 1 / tt["head"].unitsPerEm
            self.draw = lambda n, pen: gs[n].draw(pen)
            self.width = lambda n: tt["hmtx"][n][0] if "hmtx" in tt else None

    def advance(self, gid):
        """Advance width of a glyph in units of the text size, or None."""
        if gid not in self.wcache:
            w = None
            if 0 <= gid < len(self.names):
                try:
                    v = self.width(self.names[gid])
                    w = None if v is None else v * self.scale
                except Exception:
                    w = None
            self.wcache[gid] = w
        return self.wcache[gid]

    def glyph(self, gid):
        if gid not in self.cache:
            geom = None
            if 0 <= gid < len(self.names):
                pen = RingPen()
                try:
                    self.draw(self.names[gid], pen)
                    pen._closePath()
                    geom = rings_to_geom(pen.rings)
                except Exception:
                    geom = None
            self.cache[gid] = geom
        return self.cache[gid]


def page_fonts(doc, pno, cache):
    """Fonts of a page by their full name with the subset tag, as the text
    trace names them with set_subset_fontnames, and the xrefs of each base
    name without the tag, so that a span resolves to its own subset."""
    exact = collections.defaultdict(list)
    bybase = collections.defaultdict(list)
    for item in doc.get_page_fonts(pno, full=True):
        xref, base = item[0], item[3]
        if xref not in cache:
            try:
                fb = doc.extract_font(xref)
                cache[xref] = Font(fb[3], fb[1]) if fb[3] else None
            except Exception as e:
                print("font", base, e, file=sys.stderr)
                cache[xref] = None
        if xref not in exact[base]:
            exact[base].append(xref)
        b = base.split("+", 1)[-1]
        if xref not in bybase[b]:
            bybase[b].append(xref)
    return exact, bybase


def serial_of(color):
    if color is None:
        return None
    c = list(color)
    if len(c) == 1:
        c = c * 3
    if len(c) != 3:
        return -1
    r, g, b = (int(round(v * 255)) for v in c)
    return (r << 16) | (g << 8) | b


def is_white(color):
    return color is not None and len(color) in (1, 3) and min(color) > 0.999


CAP = {0: "flat", 1: "round", 2: "square"}
JOIN = {0: "mitre", 1: "round", 2: "bevel"}


def path_geoms(d):
    """Geometry of a drawing of get_drawings, or None."""
    subpaths, cur = [], None
    for it in d["items"]:
        op = it[0]
        if op == "l":
            seg = [(it[1].x, it[1].y), (it[2].x, it[2].y)]
        elif op == "c":
            seg = bezier((it[1].x, it[1].y), (it[2].x, it[2].y), (it[3].x, it[3].y), (it[4].x, it[4].y))
        elif op == "re":
            r = it[1]
            subpaths.append([(r.x0, r.y0), (r.x1, r.y0), (r.x1, r.y1), (r.x0, r.y1), (r.x0, r.y0)])
            cur = None
            continue
        elif op == "qu":
            q = it[1]
            subpaths.append([(q.ul.x, q.ul.y), (q.ur.x, q.ur.y), (q.lr.x, q.lr.y), (q.ll.x, q.ll.y), (q.ul.x, q.ul.y)])
            cur = None
            continue
        else:
            continue
        if cur is not None and abs(cur[-1][0] - seg[0][0]) < 1e-6 and abs(cur[-1][1] - seg[0][1]) < 1e-6:
            cur.extend(seg[1:])
        else:
            cur = list(seg)
            subpaths.append(cur)
    parts = []
    typ = d.get("type") or ""
    if "f" in typ:
        polys = []
        for sp in subpaths:
            if len(sp) >= 3:
                polys.append(shapely.make_valid(shapely.Polygon(sp)))
        if polys:
            if d.get("even_odd"):
                g = polys[0]
                for p in polys[1:]:
                    g = shapely.symmetric_difference(g, p)
            else:
                g = shapely.union_all(polys)
            parts.append(g)
    if "s" in typ:
        w = d.get("width") or 0.0
        w = max(w, 0.05)
        caps = d.get("lineCap") or (0, 0, 0)
        cap = CAP.get(int(caps[0]) if isinstance(caps, (tuple, list)) else int(caps), "flat")
        join = JOIN.get(int(d.get("lineJoin") or 0), "mitre")
        for sp in subpaths:
            pts = sp
            closed = d.get("closePath") and len(sp) >= 3
            if closed and pts[0] != pts[-1]:
                pts = pts + [pts[0]]
            if len(pts) == 1 or all(abs(p[0] - pts[0][0]) < 1e-9 and abs(p[1] - pts[0][1]) < 1e-9 for p in pts):
                parts.append(shapely.Point(pts[0]).buffer(w / 2) if cap == "round" else shapely.Point(pts[0]).buffer(w / 2, cap_style="square"))
                continue
            ls = shapely.LineString(pts)
            parts.append(ls.buffer(w / 2, cap_style=cap, join_style=join, mitre_limit=float(d.get("miter_limit") or 10)))
    if not parts:
        return None
    return parts[0] if len(parts) == 1 else shapely.union_all(parts)


def glyph_objects(doc, page, cache, stats):
    exact, bybase = page_fonts(doc, page.number, cache)
    stats["multi"] = sorted(b for b, xs in bybase.items() if len(xs) > 1)
    out = []
    for span in page.get_texttrace():
        if span.get("type") == 3 or span.get("opacity", 1) == 0:
            continue
        color = span.get("color")
        if is_white(color):
            continue
        s = serial_of(color)
        name = span["font"]
        xs = exact.get(name, [])
        if len(xs) == 1:
            f = cache[xs[0]]
            stats["exact"] += 1
        elif not xs and "+" not in name and len(bybase.get(name, [])) == 1:
            f = cache[bybase[name][0]]
            stats["unique"] += 1
        else:
            f = None
            stats["unresolved"] += 1
            stats["unresolved_names"].add(name)
        size = span["size"]
        dx, dy = span["dir"]
        for ucs, gid, (ox, oy), bbox in span["chars"]:
            geom = f.glyph(gid) if f else None
            # Advance width of the resolved glyph against the width that
            # MuPDF gives the character, to catch a glyph of another subset
            if f is not None and abs(dy) < 1e-6:
                adv = f.advance(gid)
                bw = bbox[2] - bbox[0]
                if adv is not None:
                    stats["checked"] += 1
                    if abs(adv * size - bw) > 0.02 * size + 0.01:
                        stats["mismatch"] += 1
                        stats["mismatch_names"].add(name)
            # Glyph with an empty outline, such as a space: no ink
            if geom is not None and geom.is_empty:
                continue
            if geom is not None:
                k = f.scale * size
                # Glyph space has y up, the page y down
                g = shapely.affinity.affine_transform(geom, [k * dx, k * dy, k * dy, -k * dx, ox, oy])
                approx = 0
            else:
                r = pymupdf.Rect(bbox)
                if not r.is_valid or r.is_empty:
                    continue
                g = shapely.box(r.x0, r.y0, r.x1, r.y1)
                approx = 1
            out.append((s, g, "glyph", approx))
    return out


def drawing_objects(page):
    out = []
    for d in page.get_drawings():
        typ = d.get("type") or ""
        color = d.get("fill") if "f" in typ else d.get("color")
        if color is None:
            color = d.get("color") if "s" in typ else d.get("fill")
        if is_white(color):
            continue
        g = path_geoms(d)
        if g is None or g.is_empty:
            continue
        out.append((serial_of(color), g, "dash" if d.get("dashes") not in (None, "", "[] 0") else "path", 0))
    return out


def layout_key(doc):
    return [(round(page.rect.width, 1), round(page.rect.height, 1),
             [(ch[2][0], ch[2][1]) for span in page.get_texttrace() for ch in span["chars"]])
            for page in doc]


def same_page(x, y, tol=0.05):
    """Tell whether two pages have the same size and glyph origins within tol."""
    if x[:2] != y[:2] or len(x[2]) != len(y[2]):
        return False
    grid = {}
    for i, (px, py) in enumerate(y[2]):
        grid.setdefault((round(px / 0.1), round(py / 0.1)), []).append(i)
    used = set()
    for px, py in x[2]:
        cx, cy = round(px / 0.1), round(py / 0.1)
        hit = next((i for dx in (-1, 0, 1) for dy in (-1, 0, 1) for i in grid.get((cx + dx, cy + dy), ())
                    if i not in used and abs(y[2][i][0] - px) <= tol and abs(y[2][i][1] - py) <= tol), None)
        if hit is None:
            return False
        used.add(hit)
    return True


def main():
    out_path, side = sys.argv[1], sys.argv[2]
    table = {}
    tpath = os.path.join(side, "grobs.tsv")
    if os.path.exists(tpath):
        with open(tpath, encoding="utf-8", errors="replace") as f:
            for line in f:
                parts = line.rstrip("\n").split("\t")
                if len(parts) >= 8:
                    table[int(parts[0])] = parts
    named = {(r << 16) | (g << 8) | b for r in (0, 127, 128, 255) for g in (0, 127, 128, 255) for b in (0, 127, 128, 255)}

    def info(s):
        if s in table:
            return table[s]
        if s in named or s is None:
            return [str(s), "Page", "-", "0", "0", "0", "0", "0"]
        return [str(s), "Unknown", "-", "0", "0", "0", "0", "0"]

    rows = []
    for pdf in sorted(glob.glob(os.path.join(side, "*.pdf"))):
        name = os.path.basename(pdf)
        if name.startswith("real-"):
            continue
        label = os.path.relpath(pdf, os.path.dirname(os.path.dirname(os.path.dirname(side))))
        doc = pymupdf.open(pdf)
        real = os.path.join(side, "real-" + name)
        if os.path.exists(real):
            a, b = layout_key(doc), layout_key(pymupdf.open(real))
            diff = [i + 1 for i, (x, y) in enumerate(zip(a, b)) if not same_page(x, y)]
            if len(a) == len(b) and not diff:
                rows.append(["L", label, "same", f"{len(a)} pages, glyph origins within 0.05 pt"])
            else:
                rows.append(["L", label, "differs", f"{len(a)} vs {len(b)} pages, pages {diff[:10]}"])
        else:
            rows.append(["L", label, "missing", ""])
        cache = {}
        for page in doc:
            W, H = page.rect.width, page.rect.height
            pno = page.number + 1
            rows.append(["P", label, str(pno), f"{W:.2f}", f"{H:.2f}"])
            stats = dict(exact=0, unique=0, unresolved=0, checked=0, mismatch=0,
                         unresolved_names=set(), mismatch_names=set(), multi=[])
            objs = glyph_objects(doc, page, cache, stats) + drawing_objects(page)
            rows.append(["F", label, str(pno), str(stats["exact"]), str(stats["unique"]),
                         str(stats["unresolved"]), str(stats["checked"]), str(stats["mismatch"]),
                         ",".join(stats["multi"]) or "-",
                         ",".join(sorted(stats["unresolved_names"] | stats["mismatch_names"])) or "-"])
            if not objs:
                continue
            unknown = sum(1 for o in objs if o[0] not in table and o[0] not in named)
            if unknown:
                rows.append(["U", label, str(pno), str(unknown)])
            serials = np.array([o[0] if o[0] is not None else -1 for o in objs])
            geoms = np.array([o[1] for o in objs], dtype=object)
            bounds = shapely.bounds(geoms)
            # Ink past the edge of the page, per grob
            past = collections.defaultdict(lambda: [1e9, 1e9, -1e9, -1e9])
            for i, (x0, y0, x1, y1) in enumerate(bounds):
                if x0 < -0.01 or y0 < -0.01 or x1 > W + 0.01 or y1 > H + 0.01:
                    b = past[serials[i]]
                    b[0] = min(b[0], x0); b[1] = min(b[1], y0); b[2] = max(b[2], x1); b[3] = max(b[3], y1)
            for s, b in past.items():
                rows.append(["E", label, str(pno)] + [f"{v:.2f}" for v in b] + info(int(s)))
            # Extent of the ink of each grob on the page
            ext = collections.defaultdict(lambda: [1e9, 1e9, -1e9, -1e9])
            for i, s in enumerate(serials):
                b = ext[int(s)]; x0, y0, x1, y1 = bounds[i]
                b[0] = min(b[0], x0); b[1] = min(b[1], y0); b[2] = max(b[2], x1); b[3] = max(b[3], y1)
            for s, b in ext.items():
                if info(s)[1] == "StaffSymbol":
                    rows.append(["S", label, str(pno)] + [f"{v:.2f}" for v in b] + info(s))

            def ext_of(s):
                return [f"{v:.2f}" for v in ext[s]]
            # Contacts
            tree = shapely.STRtree(geoms)
            ia, ib = tree.query(geoms, predicate="intersects")
            keep = (ia < ib) & (serials[ia] != serials[ib])
            ia, ib = ia[keep], ib[keep]
            if len(ia) == 0:
                continue
            inter = shapely.intersection(geoms[ia], geoms[ib])
            areas = shapely.area(inter)
            ibounds = shapely.bounds(inter)
            agg = {}
            for k in range(len(ia)):
                sa, sb = int(serials[ia[k]]), int(serials[ib[k]])
                key = (sa, sb) if sa < sb else (sb, sa)
                bx = ibounds[k]
                if np.isnan(bx[0]):
                    bx = bounds[ia[k]]
                if key not in agg:
                    agg[key] = [0.0, bx[0], bx[1], bx[2], bx[3], set()]
                e = agg[key]
                e[0] += float(areas[k]); e[1] = min(e[1], bx[0]); e[2] = min(e[2], bx[1]); e[3] = max(e[3], bx[2]); e[4] = max(e[4], bx[3])
                e[5].add(objs[ia[k]][2]); e[5].add(objs[ib[k]][2])
            for (sa, sb), e in agg.items():
                rows.append(["C", label, str(pno), f"{e[0]:.4f}", f"{e[1]:.2f}", f"{e[2]:.2f}", f"{e[3]:.2f}", f"{e[4]:.2f}",
                             ",".join(sorted(e[5]))] + info(sa) + ext_of(sa) + info(sb) + ext_of(sb))
    with open(out_path, "w", encoding="utf-8") as f:
        for r in rows:
            f.write("\t".join(r) + "\n")


if __name__ == "__main__":
    main()
