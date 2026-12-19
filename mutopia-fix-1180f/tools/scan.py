# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Collision scan of LilyPond PDFs: draws each class of object on its own
# raster and reports where two classes that should not touch share ink,
# and where two glyphs of different text runs share ink.  Classes: text
# (T), note heads, flags, accidentals, dynamics, fingerings, scripts, rests,
# dots, clefs, other glyphs, staff lines (S), short horizontal lines such as
# ledger lines (H), bar lines (Vbar), stems and other vertical lines
# (Vstem), beams and other filled polygons (B), curves such as slurs and
# ties (C), diagonal lines such as hairpins (D), and other paths (R).
# White paths, such as the boxes of \whiteout, are left out.
# Usage: scan.py OUT.tsv PDF|ZIP...
import sys, os, zipfile, collections
import numpy as np
import pymupdf
from scipy import ndimage
sys.path.insert(0, os.path.dirname(__file__))
from collide import glyphs, staff_lines, classify, new_canvas, raster, draw_path, draw_glyph, Z

MIN_AREA = float(os.environ.get("MIN_AREA", "0.15"))
DYN = set("fpmrszn")


def gcat(g):
    f, n = g["font"], g["name"]
    if not f.startswith("Emmentaler"):
        return "T"
    if f == "Emmentaler-Brace": return "Gbrace"
    if n.startswith("noteheads."): return "Ghead"
    if n.startswith("flags."): return "Gflag"
    if n.startswith("accidentals."): return "Gacc"
    if n in DYN: return "Gdyn"
    if n.startswith("fattened."): return "Gfing"
    if n.startswith("scripts."): return "Gscript"
    if n.startswith("rests."): return "Grest"
    if n.startswith("dots."): return "Gdot"
    if n.startswith("clefs."): return "Gclef"
    return "Gother"


LINES = ["S", "H", "Vbar", "Vstem", "B", "C", "D", "R"]
GLY = ["Ghead", "Gflag", "Gacc", "Gdyn", "Gfing", "Gscript", "Grest", "Gdot", "Gclef", "Gother"]
PAIRS = set()
for x in LINES + GLY:
    PAIRS.add(("T", x))
for x in ["S", "H", "Vbar", "Vstem", "B", "C", "D"]:
    PAIRS.add(("Gdyn", x))
for x in ["Vbar", "Vstem", "B", "C", "D"]:
    PAIRS.update({("Gfing", x), ("Gscript", x), ("Gacc", x), ("Grest", x), ("Gdot", x), ("Gflag", x)})
PAIRS.update({("Gacc", "H"), ("Gscript", "S"), ("Gscript", "H"), ("Gdyn", "Ghead"), ("Gdyn", "Gflag"), ("Gdyn", "Gacc"), ("Gfing", "Gacc")})
PAIRS.discard(("Gflag", "Vstem"))
PAIRS.update({("Ghead", "C"), ("Ghead", "D"), ("Ghead", "B"), ("Ghead", "Vbar"), ("Gclef", "Vstem"), ("Gclef", "B"), ("Gclef", "C"), ("Gclef", "D")})
PAIRS.update({("C", "B"), ("C", "D"), ("D", "B"), ("D", "Vstem"), ("B", "Vbar"), ("Vstem", "Vbar")})
PAIRS.update({("Gfing", "Ghead"), ("Gscript", "Ghead"), ("Gacc", "Ghead"), ("Grest", "Ghead"), ("Gdot", "Ghead"),
              ("Gacc", "Gscript"), ("Gacc", "Grest"), ("Gacc", "Gdot"), ("Grest", "Gscript"), ("Grest", "Gdot"), ("Grest", "Gfing"),
              ("Gfing", "Gscript"), ("Gdot", "Gscript"), ("Gdot", "Gfing")})


def visible(d):
    white = lambda c: c is not None and all(v > 0.95 for v in c)
    fill, color = d.get("fill"), d.get("color")
    if d["type"] == "f": return not white(fill)
    if d["type"] == "s": return not white(color)
    return not (white(fill) and white(color))


def check(name, doc, log):
    cache = {}
    for page in doc:
        W, H = page.rect.width, page.rect.height
        drawings = [d for d in page.get_drawings() if visible(d)]
        staves = staff_lines(drawings)
        canv, objs = {}, collections.defaultdict(list)

        def canvas(cat):
            if cat not in canv:
                dd, pg = new_canvas(W, H)
                canv[cat] = (dd, pg, pg.new_shape())
            return canv[cat][2]

        for d in drawings:
            c = classify(d, staves)
            draw_path(canvas(c), d)
            objs[c].append(d)
        gl = glyphs(doc, page, cache)
        for g in gl:
            c = gcat(g)
            g["cat"] = c
            draw_glyph(canvas(c), g)
        layers = {}
        for c, (dd, pg, sh) in canv.items():
            sh.commit(); layers[c] = raster(pg)
        for a, b in sorted(PAIRS):
            if a not in layers or b not in layers: continue
            both = layers[a] & layers[b]
            if not both.any(): continue
            lab, n = ndimage.label(both, structure=np.ones((3, 3)))
            for k, sl in enumerate(ndimage.find_objects(lab), 1):
                area = (lab[sl] == k).sum() / (Z * Z)
                if area < MIN_AREA: continue
                y0, y1 = sl[0].start / Z, sl[0].stop / Z; x0, x1 = sl[1].start / Z, sl[1].stop / Z
                rr = pymupdf.Rect(x0 - 0.2, y0 - 0.2, x1 + 0.2, y1 + 0.2)
                who = []
                for cat in (a, b):
                    if cat == "T" or cat.startswith("G"):
                        who.append(",".join(sorted({g["name"] for g in gl if g["cat"] == cat and g["rect"].intersects(rr)}))[:60] or cat)
                    else:
                        who.append(cat)
                print(f"{name}\tp{page.number + 1}\t{a}x{b}\t{area:.2f}\t{x0:.1f},{y0:.1f},{x1:.1f},{y1:.1f}\t{' | '.join(who)}", file=log)
        # Stems through the inside of a note head
        stems = []
        for d in objs["Vstem"]:
            r = d["rect"]; stems.append(((r.x0 + r.x1) / 2, r.y0, r.y1, r))
        heads = [g for g in gl if g["cat"] == "Ghead"]
        for x, y0, y1, r in stems:
            for h in heads:
                hr = h["rect"]
                if hr.x0 + 0.25 * hr.width < x < hr.x1 - 0.25 * hr.width:
                    ov = min(y1, hr.y1) - max(y0, hr.y0)
                    if ov > 0.3 * hr.height:
                        print(f"{name}\tp{page.number + 1}\tstem-through-head\t{ov:.2f}\t{hr.x0:.1f},{hr.y0:.1f},{hr.x1:.1f},{hr.y1:.1f}\t{h['name']} | Vstem", file=log)
        # Glyph pairs of different text runs
        cells = collections.defaultdict(list)
        for i, g in enumerate(gl):
            r = g["rect"]
            for cx in range(int(r.x0 // 20), int(r.x1 // 20) + 1):
                for cy in range(int(r.y0 // 20), int(r.y1 // 20) + 1):
                    cells[(cx, cy)].append(i)
        done = set()
        for ids in cells.values():
            for ai in range(len(ids)):
                for bi in range(ai + 1, len(ids)):
                    i, j = ids[ai], ids[bi]
                    if (i, j) in done: continue
                    done.add((i, j))
                    g, h = gl[i], gl[j]
                    if g["sid"] == h["sid"]: continue
                    cg, ch = sorted((g["cat"], h["cat"]))
                    if (cg, ch) in {("Ghead", "Ghead"), ("Gflag", "Ghead")}: continue
                    if cg == ch == "Gacc" and g["name"] == h["name"] and abs(g["rect"].x0 - h["rect"].x0) < 0.2 and abs(g["rect"].y0 - h["rect"].y0) < 0.2: continue
                    ov = g["rect"] & h["rect"]
                    if ov.is_empty or ov.width < 0.1 or ov.height < 0.1: continue
                    dd, pg = new_canvas(W, H); sh = pg.new_shape(); draw_glyph(sh, g); sh.commit()
                    pa = pg.get_pixmap(matrix=pymupdf.Matrix(Z, Z), clip=ov, colorspace=pymupdf.csGRAY)
                    dd2, pg2 = new_canvas(W, H); sh2 = pg2.new_shape(); draw_glyph(sh2, h); sh2.commit()
                    pb = pg2.get_pixmap(matrix=pymupdf.Matrix(Z, Z), clip=ov, colorspace=pymupdf.csGRAY)
                    A = np.frombuffer(pa.samples, dtype=np.uint8) < 128; B = np.frombuffer(pb.samples, dtype=np.uint8) < 128
                    if A.shape != B.shape: continue
                    area = (A & B).sum() / (Z * Z)
                    if area >= MIN_AREA:
                        print(f"{name}\tp{page.number + 1}\tglyph:{g['cat']}x{h['cat']}\t{area:.2f}\t{ov.x0:.1f},{ov.y0:.1f},{ov.x1:.1f},{ov.y1:.1f}\t{g['name']}({g['font']}) | {h['name']}({h['font']})", file=log)
        log.flush()


if __name__ == "__main__":
    with open(sys.argv[1], "w") as log:
        for arg in sys.argv[2:]:
            if arg.endswith(".zip"):
                with zipfile.ZipFile(arg) as z:
                    for m in sorted(z.namelist()):
                        if m.endswith(".pdf"):
                            check(f"{arg}::{m}", pymupdf.open(stream=z.read(m), filetype="pdf"), log)
            else:
                check(arg, pymupdf.open(arg), log)
