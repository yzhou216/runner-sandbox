# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: python3 -I overlap.py REF.pdf VAR.pdf
# For each page, attributes each glyph and drawing of VAR to a system (a
# pair of staves) by finding it in REF, where the systems are spaced
# differently but laid out alike, shifted by that system's vertical offset.
# Then, for each pair of adjacent systems, renders the ink of each alone
# and prints the gap between the bass staff of the upper system and the
# treble staff of the lower, the ink overlap in square points, and the
# vertical clearance between the two skylines (negative if they cross).
import sys
import pymupdf as fitz

Z = 4  # pixels per point


def staves(page):
    ys = []
    for d in page.get_drawings():
        for it in d["items"]:
            if it[0] == "l":
                p1, p2 = it[1], it[2]
                if abs(p1.y - p2.y) < 0.01 and abs(p2.x - p1.x) > 150:
                    ys.append(round(p1.y, 2))
    ys = sorted(set(ys))
    out, cur = [], []
    for y in ys:
        if cur and y - cur[-1] > 8:
            out.append(cur)
            cur = []
        cur.append(y)
    if cur:
        out.append(cur)
    return [s for s in out if len(s) == 5]


def elements(page):
    els = []
    for b in page.get_text("rawdict", flags=fitz.TEXT_ACCURATE_BBOXES)["blocks"]:
        for l in b.get("lines", []):
            for s in l["spans"]:
                for c in s["chars"]:
                    r = fitz.Rect(c["bbox"])
                    if r.width > 0.05 and r.height > 0.05 and c["c"].strip():
                        els.append(("g", (s["font"], c["c"]), r, None))
    for d in page.get_drawings():
        kinds = "".join(it[0] for it in d["items"])
        els.append(("d", (d["type"], kinds), fitz.Rect(d["rect"]), d))
    return els


def sig(e):
    k, key, r, _ = e
    return (k, key, round(r.x0))


def same(a, b, dy):
    ra, rb = a[2], b[2]
    return (abs(ra.x0 - rb.x0) < 0.1 and abs(ra.width - rb.width) < 0.1
            and abs(ra.height - rb.height) < 0.1 and abs(ra.y0 - dy - rb.y0) < 0.15)


def mask(els, rect, w, h):
    doc = fitz.open()
    pg = doc.new_page(width=w, height=h)
    sh = pg.new_shape()
    for k, key, r, d in els:
        if k == "g":
            sh.draw_rect(r)
            sh.finish(fill=(0, 0, 0), color=None)
            continue
        for it in d["items"]:
            if it[0] == "l":
                sh.draw_line(it[1], it[2])
            elif it[0] == "re":
                sh.draw_rect(it[1])
            elif it[0] == "qu":
                sh.draw_quad(it[1])
            elif it[0] == "c":
                sh.draw_bezier(it[1], it[2], it[3], it[4])
        fill = (0, 0, 0) if "f" in d["type"] else None
        color = (0, 0, 0) if "s" in d["type"] else None
        sh.finish(fill=fill, color=color, width=d.get("width") or 0,
                  closePath=d.get("closePath", False),
                  even_odd=d.get("even_odd", False),
                  lineCap=max(d.get("lineCap") or (0,)))
    sh.commit()
    pix = pg.get_pixmap(matrix=fitz.Matrix(Z, Z), clip=rect, colorspace=fitz.csGRAY)
    table = bytes(1 if v < 128 else 0 for v in range(256))
    return pix.width, pix.height, pix.samples.translate(table)


def main(ref_path, var_path):
    ref, var = fitz.open(ref_path), fitz.open(var_path)
    name = var_path.split("/")[-1]
    for pno in range(len(var)):
        rp, vp = ref[pno], var[pno]
        rs, vs = staves(rp), staves(vp)
        if len(rs) != len(vs) or len(vs) % 2:
            print(f"{name} p{pno + 1}: staves differ ({len(rs)} vs {len(vs)})")
            continue
        nsys = len(vs) // 2
        dy = [vs[2 * j][0] - rs[2 * j][0] for j in range(nsys)]
        index = {}
        for e in elements(rp):
            for dx in (-1, 0, 1):
                k = sig(e)
                index.setdefault((k[0], k[1], k[2] + dx), []).append(e)
        per = [[] for _ in range(nsys)]
        unmatched = 0
        for e in elements(vp):
            cands = index.get(sig(e), [])
            hits = [j for j in range(nsys) if any(same(e, c, dy[j]) for c in cands)]
            if not hits:
                unmatched += 1
                continue
            if len(hits) > 1:
                mid = (e[2].y0 + e[2].y1) / 2
                hits.sort(key=lambda j: abs(mid - (vs[2 * j][0] + vs[2 * j + 1][4]) / 2))
            per[hits[0]].append(e)
        for j in range(nsys - 1):
            gap = vs[2 * j + 2][0] - vs[2 * j + 1][4]
            band = fitz.Rect(0, vs[2 * j][0] - 20, vp.rect.width, vs[2 * j + 3][4] + 20)
            w, h, up = mask(per[j], band, vp.rect.width, vp.rect.height)
            _, _, lo = mask(per[j + 1], band, vp.rect.width, vp.rect.height)
            both = (int.from_bytes(up, "big") & int.from_bytes(lo, "big")).to_bytes(len(up), "big")
            n = both.count(1)
            clear = None
            for x in range(w):
                col_up = [y for y in range(h) if up[y * w + x]]
                col_lo = [y for y in range(h) if lo[y * w + x]]
                if col_up and col_lo:
                    c = min(col_lo) - max(col_up)
                    clear = c if clear is None else min(clear, c)
            where = ""
            if n:
                idx = [i for i in range(len(both)) if both[i]]
                xs = [i % w for i in idx]
                yy = [i // w for i in idx]
                where = (f" at x {min(xs) / Z:.0f}..{max(xs) / Z:.0f},"
                         f" y {band.y0 + min(yy) / Z:.0f}..{band.y0 + max(yy) / Z:.0f}")
            print(f"{name} p{pno + 1} systems {j + 1}/{j + 2}: gap {gap:.1f} pt,"
                  f" overlap {n / Z / Z:.2f} pt2{where},"
                  f" clearance {(clear or 0) / Z:.1f} pt")
        if unmatched:
            print(f"{name} p{pno + 1}: {unmatched} elements not found in REF")


main(sys.argv[1], sys.argv[2])
