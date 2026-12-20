# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Collision candidates in LilyPond PDFs: rasterize categories of objects
# separately and report regions where two categories that should not touch
# share ink.  Usage: collide.py OUTDIR PDF|ZIP...
import io, sys, os, zipfile, collections
import numpy as np
import pymupdf
from scipy import ndimage
from fontTools.cffLib import CFFFontSet
from fontTools.pens.basePen import BasePen
from fontTools.ttLib import TTFont

Z = 6.0          # pixels per point
MIN_AREA = 0.15  # square points of shared ink to report
pymupdf.TOOLS.set_aa_level(0)


class Font:
    def __init__(self, buf, ext):
        if ext == "cff":
            cff = CFFFontSet(); cff.decompile(io.BytesIO(buf), None)
            top = cff[cff.fontNames[0]]
            cs = top.CharStrings
            self.names = list(top.charset); self.scale = top.FontMatrix[0]
            self.draw = lambda n, pen: cs[n].draw(pen)
        else:
            tt = TTFont(io.BytesIO(buf)); gs = tt.getGlyphSet()
            self.names = tt.getGlyphOrder(); self.scale = 1 / tt["head"].unitsPerEm
            self.draw = lambda n, pen: gs[n].draw(pen)


class Outline(BasePen):
    def __init__(self, k, o, u, v):
        super().__init__(None); self.k, self.o, self.u, self.v, self.segs = k, o, u, v, []
    def p(self, pt):
        x, y = pt[0] * self.k, pt[1] * self.k
        return pymupdf.Point(self.o[0] + x * self.u[0] + y * self.v[0], self.o[1] + x * self.u[1] + y * self.v[1])
    def _moveTo(self, pt): self.start = self.cur = self.p(pt)
    def _lineTo(self, pt):
        q = self.p(pt); self.segs.append(("l", self.cur, q)); self.cur = q
    def _curveToOne(self, a, b, c):
        a, b, c = self.p(a), self.p(b), self.p(c); self.segs.append(("c", self.cur, a, b, c)); self.cur = c
    def _qCurveToOne(self, a, b):
        a, b = self.p(a), self.p(b)
        c1 = self.cur + (a - self.cur) * (2 / 3); c2 = b + (a - b) * (2 / 3)
        self.segs.append(("c", self.cur, c1, c2, b)); self.cur = b
    def _closePath(self):
        if abs(self.cur - self.start) > 1e-9: self.segs.append(("l", self.cur, self.start))
        self.cur = self.start


def page_fonts(doc, pno, cache):
    out = {}
    for xref, ext, typ, base, name, enc in doc.get_page_fonts(pno):
        if xref not in cache:
            try:
                fb = doc.extract_font(xref)
                cache[xref] = Font(fb[3], fb[1]) if fb[3] else None
            except Exception as e:
                print("font", base, e, file=sys.stderr); cache[xref] = None
        out[base.split("+", 1)[-1]] = cache[xref]
    return out


def glyphs(doc, page, cache):
    fs = page_fonts(doc, page.number, cache)
    out = []
    for sid, span in enumerate(page.get_texttrace()):
        f = fs.get(span["font"]); size = span["size"]; dx, dy = span["dir"]
        u = (dx, dy); v = (dy, -dx)
        for ucs, gid, (ox, oy), bbox in span["chars"]:
            name = f.names[gid] if f and 0 <= gid < len(f.names) else f"gid{gid}"
            segs = None
            if f:
                pen = Outline(f.scale * size, (ox, oy), u, v)
                try:
                    f.draw(name, pen); segs = pen.segs
                except Exception:
                    segs = None
            if not segs:
                continue
            xs = [pt.x for s in segs for pt in s[1:]]; ys = [pt.y for s in segs for pt in s[1:]]
            out.append(dict(name=name, font=span["font"], sid=sid, segs=segs,
                            rect=pymupdf.Rect(min(xs), min(ys), max(xs), max(ys))))
    return out


def staff_lines(drawings):
    # y and x extents of the long horizontal lines grouped in fives
    hs = []
    for d in drawings:
        for it in d["items"]:
            if it[0] == "l":
                p, q = it[1], it[2]
                if abs(p.y - q.y) < 0.01 and abs(q.x - p.x) > 40: hs.append((round(p.y, 2), min(p.x, q.x), max(p.x, q.x)))
            elif it[0] == "re":
                r = it[1]
                if r.height < 0.6 and r.width > 40: hs.append((round((r.y0 + r.y1) / 2, 2), r.x0, r.x1))
    groups = collections.defaultdict(list)
    for y, x0, x1 in hs: groups[(round(x0), round(x1))].append(y)
    staves = []
    for (x0, x1), ys in groups.items():
        ys = sorted(set(ys)); used = set()
        for i, y in enumerate(ys):
            if y in used: continue
            for z in ys[i + 1:]:
                dd = z - y
                if dd > 12: break
                if dd < 2: continue
                run = [y + k * dd for k in range(5)]
                hits = [next((w for w in ys if abs(w - r) < 0.06), None) for r in run]
                if all(h is not None for h in hits):
                    staves.append((hits[0], hits[4], dd, x0, x1)); used.update(hits); break
    return sorted(staves)


def classify(d, staves):
    items = d["items"]; r = d["rect"]; kinds = {it[0] for it in items}
    if "c" in kinds: return "C"
    if kinds <= {"l"} and len(items) == 1:
        p, q = items[0][1], items[0][2]
        if abs(p.y - q.y) < 0.01:
            if abs(q.x - p.x) > 40 and any(abs(p.y - y) < 0.1 for s in staves for y in np.linspace(s[0], s[1], 5)):
                return "S"
            return "H"
        if abs(p.x - q.x) < 0.01:
            return vkind(min(p.y, q.y), max(p.y, q.y), staves)
        return "D"
    if kinds <= {"re"} and len(items) == 1:
        rr = items[0][1]
        if rr.height < 0.6 and rr.width > 40: return "S"
        if rr.width < 3.5 and rr.height > 2.5: return vkind(rr.y0, rr.y1, staves)
        if rr.height < 1.5: return "H"
        return "R"
    if kinds <= {"l", "qu"}:
        if "qu" in kinds or d["type"] in ("f", "fs") or d.get("closePath"):
            return "B"
        first, last = items[0][1], items[-1][2]
        if len(items) >= 3 and abs(first - last) < 0.05:
            return "B"
        return "D"
    return "R"


def vkind(y0, y1, staves):
    # A bar line or span bar starts and ends on staff lines (top or bottom)
    ends = [s[0] for s in staves] + [s[1] for s in staves]
    if any(abs(y0 - e) < 0.35 for e in ends) and any(abs(y1 - e) < 0.35 for e in ends) and y1 - y0 > 10:
        return "Vbar"
    return "Vstem"


def new_canvas(w, h):
    doc = pymupdf.open(); pg = doc.new_page(width=w, height=h); return doc, pg


def raster(pg):
    pix = pg.get_pixmap(matrix=pymupdf.Matrix(Z, Z), colorspace=pymupdf.csGRAY, alpha=False)
    a = np.frombuffer(pix.samples, dtype=np.uint8).reshape(pix.height, pix.width)
    return a < 128


def draw_path(sh, d):
    for it in d["items"]:
        if it[0] == "l": sh.draw_line(it[1], it[2])
        elif it[0] == "c": sh.draw_bezier(it[1], it[2], it[3], it[4])
        elif it[0] == "re": sh.draw_rect(it[1])
        elif it[0] == "qu": sh.draw_quad(it[1])
    lc = d.get("lineCap") or (0,)
    w = d.get("width") or 0
    fill = d.get("fill"); color = d.get("color")
    if d["type"] == "f": color = None
    if d["type"] == "s": fill = None
    sh.finish(fill=(0, 0, 0) if fill is not None else None, color=(0, 0, 0) if color is not None else None,
              width=w if color is not None else 0, closePath=bool(d.get("closePath")), even_odd=bool(d.get("even_odd")),
              lineCap=max(lc) if isinstance(lc, (tuple, list)) else lc, lineJoin=int(d.get("lineJoin") or 0),
              dashes=d.get("dashes") if d.get("dashes") and d.get("dashes") != "[] 0" else None)


def draw_glyph(sh, g):
    for s in g["segs"]:
        if s[0] == "l": sh.draw_line(s[1], s[2])
        else: sh.draw_bezier(s[1], s[2], s[3], s[4])
    sh.finish(color=None, fill=(0, 0, 0), closePath=False, even_odd=False)


def gcat(g):
    if g["font"].startswith("Emmentaler"):
        n = g["name"]
        if n.startswith("noteheads."): return "Ghead"
        if n.startswith("flags."): return "Gflag"
        if g["font"] == "Emmentaler-Brace": return "Gbrace"
        return "Gother"
    return "T"


PAIRS = [
    ("T", "Ghead"), ("T", "Gflag"), ("T", "Gother"), ("T", "S"), ("T", "H"), ("T", "Vbar"), ("T", "Vstem"),
    ("T", "B"), ("T", "C"), ("T", "D"), ("T", "R"),
    ("Gother", "C"), ("Ghead", "C"), ("Gflag", "C"),
    ("Gother", "B"), ("Ghead", "B"), ("Gflag", "B"),
    ("Gother", "D"), ("Ghead", "D"), ("Gflag", "D"),
    ("Gother", "Vstem"), ("Ghead", "Vbar"), ("Gflag", "Vbar"), ("Gother", "Vbar"),
    ("C", "B"), ("C", "D"), ("D", "B"), ("D", "Vstem"), ("D", "Vbar"), ("B", "Vbar"), ("C", "Vbar"),
    ("Gother", "H"),
]


def check(name, doc, outdir, cache, log):
    for page in doc:
        W, H = page.rect.width, page.rect.height
        drawings = page.get_drawings()
        staves = staff_lines(drawings)
        layers = {}
        canv = {}
        def canvas(cat):
            if cat not in canv:
                canv[cat] = new_canvas(W, H) + (None,)
                canv[cat] = (canv[cat][0], canv[cat][1], canv[cat][1].new_shape())
            return canv[cat][2]
        objs = collections.defaultdict(list)
        for d in drawings:
            c = classify(d, staves)
            draw_path(canvas(c), d)
            objs[c].append(d["rect"])
        gl = glyphs(doc, page, cache)
        for g in gl:
            c = gcat(g)
            draw_glyph(canvas(c), g)
            objs[c].append(g["rect"])
        for c, (dd, pg, sh) in canv.items():
            sh.commit(); layers[c] = raster(pg)
        for a, b in PAIRS:
            if a not in layers or b not in layers: continue
            both = layers[a] & layers[b]
            if not both.any(): continue
            lab, n = ndimage.label(both, structure=np.ones((3, 3)))
            for k, sl in enumerate(ndimage.find_objects(lab), 1):
                area = (lab[sl] == k).sum() / (Z * Z)
                if area < MIN_AREA: continue
                y0, y1 = sl[0].start / Z, sl[0].stop / Z; x0, x1 = sl[1].start / Z, sl[1].stop / Z
                rr = pymupdf.Rect(x0, y0, x1, y1)
                who = []
                for cat in (a, b):
                    if cat.startswith("G") or cat == "T":
                        hits = [g for g in gl if gcat(g) == cat and g["rect"].intersects(rr)]
                        who.append(",".join(sorted(set(g["name"] for g in hits)))[:60])
                    else:
                        who.append(cat)
                print(f"{name}\tp{page.number + 1}\t{a}x{b}\t{area:.2f}\t{x0:.1f},{y0:.1f},{x1:.1f},{y1:.1f}\t{' | '.join(who)}", file=log)
        # Glyph pairs of different spans within one category group
        groups = collections.defaultdict(list)
        for g in gl: groups["T" if gcat(g) == "T" else "G"].append(g)
        allg = gl
        for i, g in enumerate(allg):
            for h in allg[i + 1:]:
                if g["sid"] == h["sid"]: continue
                ov = g["rect"] & h["rect"]
                if ov.is_empty or ov.width < 0.1 or ov.height < 0.1: continue
                cg, ch = gcat(g), gcat(h)
                # pixel test
                clip = ov
                dd, pg = new_canvas(W, H); sh = pg.new_shape(); draw_glyph(sh, g); sh.commit()
                pa = pg.get_pixmap(matrix=pymupdf.Matrix(Z, Z), clip=clip, colorspace=pymupdf.csGRAY)
                dd2, pg2 = new_canvas(W, H); sh2 = pg2.new_shape(); draw_glyph(sh2, h); sh2.commit()
                pb = pg2.get_pixmap(matrix=pymupdf.Matrix(Z, Z), clip=clip, colorspace=pymupdf.csGRAY)
                A = np.frombuffer(pa.samples, dtype=np.uint8) < 128; B = np.frombuffer(pb.samples, dtype=np.uint8) < 128
                if A.shape != B.shape: continue
                area = (A & B).sum() / (Z * Z)
                if area >= MIN_AREA:
                    print(f"{name}\tp{page.number + 1}\tglyph:{cg}x{ch}\t{area:.2f}\t{ov.x0:.1f},{ov.y0:.1f},{ov.x1:.1f},{ov.y1:.1f}\t{g['name']}({g['font']}) | {h['name']}({h['font']})", file=log)
        log.flush()


if __name__ == "__main__":
    outdir = sys.argv[1]
    for arg in sys.argv[2:]:
      with open(os.path.join(outdir, os.path.basename(arg) + ".tsv"), "w") as log:
            if arg.endswith(".zip"):
                with zipfile.ZipFile(arg) as z:
                    for m in sorted(z.namelist()):
                        if m.endswith(".pdf"):
                            check(f"{os.path.basename(arg)}:{m}", pymupdf.open(stream=z.read(m), filetype="pdf"), outdir, {}, log)
            else:
                check(os.path.basename(arg), pymupdf.open(arg), outdir, {}, log)
