# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: exact.py PDF LINKSUBSTR GLYPH OUT.txt [OUTDIR]
#
# Exact distance between one accidental and the curves (slurs and ties)
# near it on every page of PDF.  The accidental is the glyph named GLYPH
# (such as accidentals.flat) just left of the note head whose
# point-and-click link contains LINKSUBSTR (such as iv-violin1.ily:39:).
# For each curve whose ink lies within 1 pt of it, three methods:
#
#   A. polygons: the glyph outline from the embedded font and the curve's
#      path from the PDF, flattened to within 1e-7 pt, the stroke of the
#      curve buffered with 1024 segments a quarter circle; shared area and
#      distance by shapely.
#   B. curves: the minimum distance between the Bezier segments of the
#      glyph outline and those of the curve's path, by dense sampling and
#      Newton refinement on the two curve parameters, less half the
#      stroke width of the curve; overlap by point-in-polygon tests.
#   C. raster: MuPDF renders the page without antialiasing at 0.005,
#      0.0005 and 0.00005 pt a pixel around the nearest points; the pixels on the
#      segment between the two nearest ink points and the connected ink
#      components of a small window tell whether the inks join.
import sys
import os
import math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import pymupdf
import shapely
from shapely.geometry import Polygon, Point
from scipy.optimize import minimize
from scipy import ndimage
from fontTools.pens.recordingPen import RecordingPen
import geomx as geom


def glyph_segments(f, gid, ox, oy, k, dx, dy):
    """Bezier segments of a glyph outline in page coordinates, as arrays of
    2 (line) or 4 (cubic) points."""
    name = f.names[gid]
    pen = RecordingPen()
    f.drawf(name, pen)
    T = lambda p: (ox + k * (p[0] * dx + p[1] * dy), oy + k * (p[0] * dy - p[1] * dx))
    segs, cur, start = [], None, None
    for op, args in pen.value:
        if op == "moveTo":
            cur = start = T(args[0])
        elif op == "lineTo":
            q = T(args[0])
            segs.append(np.array([cur, q]))
            cur = q
        elif op == "curveTo":
            a, b, c = (T(p) for p in args)
            segs.append(np.array([cur, a, b, c]))
            cur = c
        elif op == "qCurveTo":
            a, c = T(args[0]), T(args[1])
            c1 = (cur[0] + 2 * (a[0] - cur[0]) / 3, cur[1] + 2 * (a[1] - cur[1]) / 3)
            c2 = (c[0] + 2 * (a[0] - c[0]) / 3, c[1] + 2 * (a[1] - c[1]) / 3)
            segs.append(np.array([cur, c1, c2, c]))
            cur = c
        elif op in ("closePath", "endPath"):
            if cur is not None and start is not None and (abs(cur[0] - start[0]) > 1e-12 or abs(cur[1] - start[1]) > 1e-12):
                segs.append(np.array([cur, start]))
            cur = start
    return segs


def path_segments(drawings):
    segs = []
    for d in drawings:
        for it in d["items"]:
            if it[0] == "l":
                segs.append(np.array([(it[1].x, it[1].y), (it[2].x, it[2].y)]))
            elif it[0] == "c":
                segs.append(np.array([(p.x, p.y) for p in it[1:5]]))
            elif it[0] == "re":
                r = it[1]
                pts = [(r.x0, r.y0), (r.x1, r.y0), (r.x1, r.y1), (r.x0, r.y1), (r.x0, r.y0)]
                segs += [np.array([pts[i], pts[i + 1]]) for i in range(4)]
    return segs


def ev(seg, t):
    t = np.asarray(t, float)[..., None]
    if len(seg) == 2:
        return (1 - t) * seg[0] + t * seg[1]
    m = 1 - t
    return m ** 3 * seg[0] + 3 * m * m * t * seg[1] + 3 * m * t * t * seg[2] + t ** 3 * seg[3]


def seg_min_dist(s1, s2, n=600):
    t = np.linspace(0, 1, n)
    a, b = ev(s1, t), ev(s2, t)
    d = np.hypot(a[:, None, 0] - b[None, :, 0], a[:, None, 1] - b[None, :, 1])
    i, j = np.unravel_index(np.argmin(d), d.shape)
    f = lambda v: float(np.hypot(*(ev(s1, v[0]) - ev(s2, v[1]))))
    best = (d[i, j], t[i], t[j])
    r = minimize(f, x0=[t[i], t[j]], bounds=[(0, 1), (0, 1)], method="L-BFGS-B",
                 options=dict(ftol=1e-16, gtol=1e-14, maxiter=500))
    if r.fun < best[0]:
        best = (r.fun, r.x[0], r.x[1])
    return best


def curves_min_dist(A, B):
    best = (math.inf, None, None, None, None)
    for s1 in A:
        b1 = (s1[:, 0].min(), s1[:, 1].min(), s1[:, 0].max(), s1[:, 1].max())
        for s2 in B:
            b2 = (s2[:, 0].min(), s2[:, 1].min(), s2[:, 0].max(), s2[:, 1].max())
            gap = math.hypot(max(b1[0] - b2[2], 0, b2[0] - b1[2]), max(b1[1] - b2[3], 0, b2[1] - b1[3]))
            if gap > best[0]:
                continue
            d, t1, t2 = seg_min_dist(s1, s2)
            if d < best[0]:
                best = (d, s1, t1, s2, t2)
    d, s1, t1, s2, t2 = best
    return d, ev(s1, t1), ev(s2, t2)


def main():
    pdf, sub, gname, out = sys.argv[1:5]
    outdir = sys.argv[5] if len(sys.argv) > 5 else os.path.dirname(out)
    os.makedirs(outdir, exist_ok=True)
    doc = pymupdf.open(pdf)
    fonts = geom.FontCache(doc)
    w = open(out, "w")
    P = lambda *a: print(*a, file=w, flush=True)
    P(f"file {pdf}")
    for page in doc:
        links = [((ln["from"].x0, ln["from"].y0, ln["from"].x1, ln["from"].y1), ln.get("uri") or "") for ln in page.get_links()]
        if not any(sub in u for _, u in links):
            continue
        geom.FLAT_TOL = 1e-4
        objs, staves, ss, erasers, unerased = geom.page_objects(doc, page, fonts.page_fonts(page.number))
        accs = []
        # Accidentals have no links of their own: take the one whose right
        # edge lies just left of a note-head-sized link containing LINKSUBSTR
        # and overlapping it vertically
        for o in objs:
            if o["cls"] == "acc" and o["name"] == gname:
                x0, y0, x1, y1 = o["geom"].bounds
                for r, u in links:
                    if (sub in u and r[2] - r[0] < 12 and r[3] - r[1] < 12
                            and x1 - 1.0 <= r[0] <= x1 + 3.0 and r[1] < y1 and r[3] > y0):
                        accs.append((o, u))
                        break
        drawings = {d["seqno"]: d for d in page.get_drawings()}
        for acc, uri in accs:
            P(f"\n== page {page.number + 1}: {acc['name']} {uri}")
            src = acc["src"]
            _, f, gid, ox, oy, k, dx, dy, lw = src
            P(f"glyph gid {gid} origin ({ox!r}, {oy!r}) scale {k!r} dir ({dx}, {dy}) bounds {acc['geom'].bounds}")
            curves = [o for o in objs if o["cls"] == "curve" and o["geom"].distance(acc["geom"]) < 1.0]
            if not curves:
                P("no curve within 1 pt")
            gA = geom.refine(acc, 1e-7)
            gsegs = glyph_segments(f, gid, ox, oy, k, dx, dy)
            for c in curves:
                ds = c["src"][1]
                curi = ""
                cb = c["geom"].bounds
                for r, u in links:
                    if abs(r[0] - cb[0]) < 0.5 and abs(r[2] - cb[2]) < 0.5 and abs(r[1] - cb[1]) < 0.5 and abs(r[3] - cb[3]) < 0.5:
                        curi = u
                P(f"\n-- curve {curi} bounds {tuple(round(v, 4) for v in cb)}")
                for d in ds:
                    P(f"   drawing seqno {d['seqno']} type {d['type']} width {d.get('width')!r} cap {d.get('lineCap')} join {d.get('lineJoin')} "
                      f"even_odd {d.get('even_odd')} closePath {d.get('closePath')} items {len(d['items'])}")
                    for it in d["items"]:
                        P("     " + it[0] + " " + " ".join(f"({p.x!r},{p.y!r})" for p in it[1:] if isinstance(p, pymupdf.Point)))
                # A
                old_q = geom.QUAD_SEGS
                geom.QUAD_SEGS = 1024
                gB = geom.refine(c, 1e-7)
                geom.QUAD_SEGS = old_q
                inter = gA.intersection(gB)
                area = inter.area if not inter.is_empty else 0.0
                dist = gA.distance(gB)
                P(f"A polygons (1e-7 pt): shared area {area:.6g} pt^2, distance {dist:.6g} pt; vertices glyph {shapely.get_num_coordinates(gA)} curve {shapely.get_num_coordinates(gB)}")
                fill_only = None
                for d in ds:
                    if "f" in d["type"]:
                        old = geom.FLAT_TOL
                        geom.FLAT_TOL = 1e-7
                        dd = dict(d)
                        dd["type"] = "f"
                        fill_only = geom.drawing_geom(dd)
                        geom.FLAT_TOL = old
                if fill_only is not None:
                    P(f"A' fill of the curve alone, without its stroke: shared area {gA.intersection(fill_only).area:.6g}, distance {gA.distance(fill_only):.6g}")
                # B
                csegs = path_segments(ds)
                dmin, pg, pc = curves_min_dist(gsegs, csegs)
                widths = [d.get("width") or 0.0 for d in ds if "s" in d["type"]]
                half = (max(widths) / 2) if widths else 0.0
                inside_g = any(fill_only is not None and fill_only.contains(Point(*ev(s, t))) for s in gsegs for t in (0.0, 0.5))
                inside_c = any(gA.contains(Point(*ev(s, t))) for s in csegs for t in (0.0, 0.5))
                gap = dmin - half
                P(f"B curves: minimum distance between the glyph outline and the curve path {dmin:.9g} pt at glyph ({pg[0]:.6f}, {pg[1]:.6f}) and path ({pc[0]:.6f}, {pc[1]:.6f}); "
                  f"half stroke width {half:.9g}; ink gap {gap:.9g} pt ({'overlap' if gap < 0 else 'gap'}); "
                  f"glyph point in curve fill {inside_g}, curve point in glyph {inside_c}")
                # C
                if dmin < 0.5:
                    u = (pg - pc) / (np.hypot(*(pg - pc)) or 1)
                    pink = pc + u * half
                    mid = (pg + pink) / 2
                    pymupdf.TOOLS.set_aa_level(0)
                    seglen = float(np.hypot(*(pg - pink)))
                    for zoom in (200.0, 2000.0, 20000.0):
                        # Window covering the segment with 20 pixels to spare
                        rad = 0.5 * seglen + 20 / zoom
                        if 2 * rad * zoom > 4000:
                            P(f"C raster zoom {zoom:g}: skipped, window {2 * rad * zoom:.0f} px")
                            continue
                        clip = pymupdf.Rect(mid[0] - rad, mid[1] - rad, mid[0] + rad, mid[1] + rad)
                        # Translated so that the window sits at the device origin: MuPDF
                        # draws nothing about 2^20 pixels away from it
                        m = pymupdf.Matrix(zoom, 0, 0, zoom, -clip.x0 * zoom, -clip.y0 * zoom)
                        pix = page.get_pixmap(matrix=m, clip=clip, colorspace=pymupdf.csGRAY, alpha=False)
                        a = np.frombuffer(pix.samples, np.uint8).reshape(pix.height, pix.width)
                        inkm = a < 128
                        tag = f"{os.path.basename(pdf)}-p{page.number + 1}-{int(zoom)}"
                        pix.save(os.path.join(outdir, f"{tag}.png"))
                        topx = lambda p: (int(math.floor((p[0] - clip.x0) * zoom)), int(math.floor((p[1] - clip.y0) * zoom)))
                        # Pixels on the segment from the curve's nearest ink point to the glyph's
                        n = 4000
                        white_run = 0
                        whites = 0
                        for i in range(n + 1):
                            p = pink + (pg - pink) * i / n
                            x, y = topx(p)
                            if 0 <= x < pix.width and 0 <= y < pix.height and not inkm[y, x]:
                                whites += 1
                        lab, nlab = ndimage.label(inkm, structure=np.ones((3, 3)))
                        # Components that reach a pixel near each of the two nearest points
                        def comp_near(p):
                            x, y = topx(p)
                            best = None
                            for yy in range(max(0, y - 3), min(pix.height, y + 4)):
                                for xx in range(max(0, x - 3), min(pix.width, x + 4)):
                                    if lab[yy, xx]:
                                        dd = (xx - x) ** 2 + (yy - y) ** 2
                                        if best is None or dd < best[0]:
                                            best = (dd, lab[yy, xx])
                            return best[1] if best else 0
                        cg, cc = comp_near(pg + u * 2 / zoom), comp_near(pink - u * 2 / zoom)
                        pxgap = ""
                        if cg and cc and cg != cc:
                            dt = ndimage.distance_transform_edt(lab != cc)
                            pxgap = f"; nearest pixels of the two components {dt[lab == cg].min():.1f} px apart ({dt[lab == cg].min() / zoom:.6g} pt, pixel centres)"
                        # Sanity check: the ink pixels at the two nearest points
                        gx, gy = topx(pg + u * 2 / zoom)
                        cx, cy = topx(pink - u * 2 / zoom)
                        sane = (0 <= gx < pix.width and 0 <= gy < pix.height and 0 <= cx < pix.width and 0 <= cy < pix.height)
                        P(f"C raster zoom {zoom:g}: window {pix.width}x{pix.height} px, ink fraction {inkm.mean():.4f}, "
                          f"inside the glyph 2 px from its nearest point {'ink' if sane and inkm[gy, gx] else 'white or outside'}, "
                          f"inside the curve ink 2 px from its nearest point {'ink' if sane and inkm[cy, cx] else 'white or outside'}")
                        P(f"C raster zoom {zoom:g} ({72 * zoom:g} dpi, {1 / zoom:g} pt a pixel), window {2 * rad:.6g} pt: "
                          f"{whites} of {n + 1} samples on the segment between the nearest ink points are white "
                          f"(segment {np.hypot(*(pg - pink)) * zoom:.2f} px); ink components in the window {nlab}; "
                          f"component at the glyph side {cg}, at the curve side {cc}: {'joined' if cg and cg == cc else 'separate'}{pxgap}")
                    pymupdf.TOOLS.set_aa_level(8)
    w.close()


if __name__ == "__main__":
    main()
