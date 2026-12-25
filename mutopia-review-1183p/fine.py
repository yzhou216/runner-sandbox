# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: fine.py PIECEDIR JOBS.tsv OUT.tsv
#
# Measures the ink of small regions of PDF pages finely, by two methods.
# JOBS.tsv has the columns label, pdf (a file of PIECEDIR or ZIP/MEMBER),
# page, x0, y0, x1, y1 (PyMuPDF coordinates, y down).
#
# Method A: geom_fine.py, the outlines of the glyphs from the embedded
# fonts and the paths, each curve flattened into 4000 chords (chord error
# far below 1e-5 pt for these sizes), strokes buffered with 512 segments a
# quarter circle; the shared area and the distance of each pair of objects
# of the region within 0.05 pt, natural pairs included and marked.
#
# Method B: the distance between the Bezier curves themselves, glyph
# outlines and path segments, sampled and refined with a bounded
# minimizer on (t, u), less half the stroke width of a stroked path; a
# negative value is the depth by which a stroke reaches into the other
# object's outline.
import io
import os
import sys
import zipfile
import numpy as np
import pymupdf
from scipy.optimize import minimize
from fontTools.pens.recordingPen import RecordingPen
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geom_fine as G


def open_pdf(piecedir, key):
    if "/" in key and key.split("/", 1)[0].endswith(".zip"):
        z, m = key.split("/", 1)
        with zipfile.ZipFile(os.path.join(piecedir, z)) as zf:
            data = zf.read(m)
    else:
        data = open(os.path.join(piecedir, key), "rb").read()
    return pymupdf.open(stream=data, filetype="pdf")


def cubic_line(p, q):
    p, q = np.asarray(p, float), np.asarray(q, float)
    return np.array([p, p + (q - p) / 3, p + 2 * (q - p) / 3, q])


def drawing_segments(d):
    segs = []
    for it in d["items"]:
        k = it[0]
        if k == "l":
            segs.append(cubic_line((it[1].x, it[1].y), (it[2].x, it[2].y)))
        elif k == "c":
            segs.append(np.array([[p.x, p.y] for p in it[1:5]], float))
        elif k == "re":
            r = it[1]
            c = [(r.x0, r.y0), (r.x1, r.y0), (r.x1, r.y1), (r.x0, r.y1)]
            segs += [cubic_line(c[i], c[(i + 1) % 4]) for i in range(4)]
        elif k == "qu":
            q = it[1]
            c = [(q.ul.x, q.ul.y), (q.ur.x, q.ur.y), (q.lr.x, q.lr.y), (q.ll.x, q.ll.y)]
            segs += [cubic_line(c[i], c[(i + 1) % 4]) for i in range(4)]
    return segs


class RawFont:
    def __init__(self, font):
        self.font = font
        self.cache = {}

    def segments(self, gid):
        if gid in self.cache:
            return self.cache[gid]
        f = self.font
        name = f.names[gid] if 0 <= gid < len(f.names) else None
        pen = RecordingPen()
        try:
            f.drawf(name, pen)
        except Exception:
            pass
        segs, cur, start = [], None, None
        for op, args in pen.value:
            if op == "moveTo":
                cur = start = np.array(args[0], float)
            elif op == "lineTo":
                q = np.array(args[0], float)
                segs.append(cubic_line(cur, q))
                cur = q
            elif op == "curveTo":
                a, b, q = (np.array(v, float) for v in args)
                segs.append(np.array([cur, a, b, q]))
                cur = q
            elif op == "qCurveTo":
                pts = [np.array(v, float) for v in args]
                # Split implied on-curve points of TrueType quadratics
                ctrl = pts[:-1]
                for i, c in enumerate(ctrl):
                    q = pts[-1] if i == len(ctrl) - 1 else (c + ctrl[i + 1]) / 2
                    segs.append(np.array([cur, cur + 2 / 3 * (c - cur), q + 2 / 3 * (c - q), q]))
                    cur = q
            elif op in ("closePath", "endPath"):
                if cur is not None and start is not None and np.hypot(*(cur - start)) > 1e-9:
                    segs.append(cubic_line(cur, start))
                cur = start
        self.cache[gid] = segs
        return segs


def bez(c, t):
    t = np.asarray(t)[..., None]
    m = 1 - t
    return m ** 3 * c[0] + 3 * m * m * t * c[1] + 3 * m * t * t * c[2] + t ** 3 * c[3]


def seg_dist(a, b, best):
    ba = (a[:, 0].min(), a[:, 1].min(), a[:, 0].max(), a[:, 1].max())
    bb = (b[:, 0].min(), b[:, 1].min(), b[:, 0].max(), b[:, 1].max())
    gx = max(bb[0] - ba[2], ba[0] - bb[2], 0)
    gy = max(bb[1] - ba[3], ba[1] - bb[3], 0)
    if np.hypot(gx, gy) > best:
        return best
    ts = np.linspace(0, 1, 97)
    pa, pb = bez(a, ts), bez(b, ts)
    dm = np.hypot(pa[:, None, 0] - pb[None, :, 0], pa[:, None, 1] - pb[None, :, 1])
    i, j = np.unravel_index(np.argmin(dm), dm.shape)
    f = lambda v: float(np.sum((bez(a, v[0]) - bez(b, v[1])) ** 2))
    r = minimize(f, [ts[i], ts[j]], bounds=[(0, 1), (0, 1)], method="L-BFGS-B",
                 options=dict(ftol=1e-30, gtol=1e-16, maxiter=500))
    return min(best, float(np.sqrt(r.fun)), float(dm[i, j]))


def obj_dist(sa, sb):
    best = np.inf
    for a, wa in sa:
        for b, wb in sb:
            d = seg_dist(a, b, best + (wa + wb) / 2) - (wa + wb) / 2
            best = min(best, d)
    return best


def main():
    piecedir, jobs, out = sys.argv[1:4]
    fo = open(out, "w")
    print("label\tpdf\tpage\tclsA\tnameA\tclsB\tnameB\tnatural\tA_area\tA_dist\tB_curve_dist\tboxA\tboxB", file=fo)
    for line in open(jobs):
        if not line.strip() or line.startswith("label"):
            continue
        label, key, page, x0, y0, x1, y1 = line.rstrip("\n").split("\t")[:7]
        region = tuple(float(v) for v in (x0, y0, x1, y1))
        G.REGION = region
        doc = open_pdf(piecedir, key)
        pg = doc[int(page) - 1]
        fc = G.FontCache(doc)
        fonts = fc.page_fonts(pg.number)
        objs, staves, ss, erasers, unerased = G.page_objects(doc, pg, fonts)
        # Raw segments of each object, matched by seqno (paths) or by the
        # glyph position (glyphs)
        raw = {}
        rects = {}
        for d in pg.get_drawings():
            if not G._hit(tuple(d["rect"])):
                continue
            w = (d.get("width") or 0.0) if "s" in d["type"] else 0.0
            segs = drawing_segments(d)
            lst = [(s, 0.0) for s in segs] if "f" in d["type"] else []
            if w:
                lst += [(s, max(w, 0.1)) for s in segs]
            raw[("d", d["seqno"])] = lst
            rects[d["seqno"]] = tuple(round(v, 3) for v in d["rect"])
        rf = {}
        for span in pg.get_texttrace():
            f = fonts.get(span["font"])
            if f is None:
                continue
            r = rf.setdefault(id(f), RawFont(f))
            k = f.scale * span["size"]
            dx, dy = span["dir"]
            for ucs, gid, (ox, oy), bbox in span["chars"]:
                if not G._hit(tuple(bbox)):
                    continue
                segs = []
                for s in r.segments(gid):
                    x = ox + k * (s[:, 0] * dx + s[:, 1] * dy)
                    y = oy + k * (s[:, 0] * dy - s[:, 1] * dx)
                    segs.append((np.column_stack([x, y]), 0.0))
                raw.setdefault(("g", span["seqno"]), []).extend([(gid, ox, oy, segs)])

        def segs_of(o):
            if o.get("sid") is None:
                s = o["seqno"]
                out = list(raw.get(("d", s), []))
                # A fill and a stroke of the same path, which geom.py
                # takes as one object with the seqno of the second
                if s - 1 in rects and rects.get(s - 1) == rects.get(s):
                    out += raw.get(("d", s - 1), [])
                return out
            cands = raw.get(("g", o["seqno"]), [])
            bx = o["geom"].bounds
            for gid, ox, oy, segs in cands:
                if not segs:
                    continue
                pts = np.concatenate([bez(s, np.linspace(0, 1, 65)) for s, _ in segs])
                xs, ys = pts[:, 0], pts[:, 1]
                if abs(xs.min() - bx[0]) < 0.02 and abs(ys.min() - bx[1]) < 0.02 \
                        and abs(xs.max() - bx[2]) < 0.02 and abs(ys.max() - bx[3]) < 0.02:
                    return segs
            return []
        sel = [o for o in objs if G._hit(o["geom"].bounds)]
        import shapely
        tree = shapely.STRtree([o["geom"] for o in sel])
        L, R = tree.query([o["geom"] for o in sel], predicate="dwithin", distance=0.05)
        for i, j in zip(L.tolist(), R.tolist()):
            if i >= j:
                continue
            a, b = sel[i], sel[j]
            if a["cls"] == "staff" and b["cls"] == "staff":
                continue
            inter = a["geom"].intersection(b["geom"])
            area = inter.area if not inter.is_empty else 0.0
            dist = 0.0 if area > 0 else a["geom"].distance(b["geom"])
            reg = inter.bounds if area > 0 else shapely.shortest_line(a["geom"], b["geom"]).bounds
            if not G._hit(reg):
                continue
            nat = G.natural(a, b, ((reg[0] + reg[2]) / 2, (reg[1] + reg[3]) / 2), False, reg, staves)
            bd = obj_dist(segs_of(a), segs_of(b)) if dist < 0.02 else float("nan")
            fb = lambda g: ",".join(f"{v:.4f}" for v in g.bounds)
            print(label, key, page, a["cls"], a["name"], b["cls"], b["name"], int(nat), f"{area:.3e}", f"{dist:.6f}",
                  f"{bd:.6f}", fb(a["geom"]), fb(b["geom"]), sep="\t", file=fo)
        fo.flush()
        doc.close()
    fo.close()


if __name__ == "__main__":
    main()
