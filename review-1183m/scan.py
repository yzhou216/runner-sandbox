# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Ink geometry of a colored engraving.

Usage: python3 scan.py OUTLINED.pdf TABLE.tsv REPORT.json

OUTLINED.pdf is the PostScript of a run with rv-color.ily, converted by
Ghostscript with -dNoOutputFonts, so that every glyph is a path.  Each path
is flattened to polygons (curves within FLAT pt), and every pair of grobs
whose polygons lie within NEAR pt of each other is measured.  A contact is a
distance of 0 (shared area or touching edges).  Pairs that notation always
draws touching are left out by the rules in inherent().
"""

import hashlib
import json
import math
import sys
from collections import defaultdict

import fitz
import numpy as np
import shapely
from shapely.geometry import LineString, LinearRing, Polygon

FLAT = 0.002
FINE = 1e-5
QSEG = 8
NEAR = 0.03
REPORT = 0.01

# Grobs that sit in the staff and cross its lines by design
IN_STAFF = {
    "NoteHead", "Rest", "MultiMeasureRest", "Accidental", "AccidentalCautionary",
    "AccidentalSuggestion", "Clef", "CueClef", "CueEndClef", "KeySignature",
    "KeyCancellation", "TimeSignature", "BarLine", "Stem", "Beam", "Flag", "Dots",
    "Slur", "PhrasingSlur", "Tie", "LaissezVibrerTie", "RepeatTie", "Arpeggio",
    "StemTremolo", "Custos", "Glissando", "RepeatSlash", "PercentRepeat",
    "DoublePercentRepeat", "TrillPitchHead", "ParenthesesItem", "NoteHeadOutline",
    "BreathingSign", "ClusterSpanner", "AmbitusNoteHead", "AmbitusLine",
    "AmbitusAccidental", "Parentheses",
}
STAFF_CONNECTORS = {"SpanBar", "SystemStartBar", "SystemStartBrace", "SystemStartSquare"}
DIGITS_IN_STAFF = {"Fingering", "StringNumber", "TupletNumber"}


def flatten_cubic(p0, p1, p2, p3, out, depth=0):
    # Adaptive subdivision until the control points lie within FLAT of the chord
    dx, dy = p3[0] - p0[0], p3[1] - p0[1]
    d2 = abs((p1[0] - p3[0]) * dy - (p1[1] - p3[1]) * dx)
    d3 = abs((p2[0] - p3[0]) * dy - (p2[1] - p3[1]) * dx)
    norm = math.hypot(dx, dy)
    if depth > 24 or (d2 + d3) <= FLAT * max(norm, 1e-9):
        out.append(p3)
        return
    p01 = ((p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2)
    p12 = ((p1[0] + p2[0]) / 2, (p1[1] + p2[1]) / 2)
    p23 = ((p2[0] + p3[0]) / 2, (p2[1] + p3[1]) / 2)
    p012 = ((p01[0] + p12[0]) / 2, (p01[1] + p12[1]) / 2)
    p123 = ((p12[0] + p23[0]) / 2, (p12[1] + p23[1]) / 2)
    m = ((p012[0] + p123[0]) / 2, (p012[1] + p123[1]) / 2)
    flatten_cubic(p0, p01, p012, m, out, depth + 1)
    flatten_cubic(m, p123, p23, p3, out, depth + 1)


def subpaths(items):
    paths, cur, last = [], [], None
    for it in items:
        kind = it[0]
        if kind == "re":
            r = it[1]
            if cur:
                paths.append(cur)
            paths.append([(r.x0, r.y0), (r.x1, r.y0), (r.x1, r.y1), (r.x0, r.y1), (r.x0, r.y0)])
            cur, last = [], None
            continue
        if kind == "qu":
            q = it[1]
            if cur:
                paths.append(cur)
            paths.append([tuple(q.ul), tuple(q.ur), tuple(q.lr), tuple(q.ll), tuple(q.ul)])
            cur, last = [], None
            continue
        start = (it[1].x, it[1].y)
        if last is None or abs(start[0] - last[0]) > 1e-6 or abs(start[1] - last[1]) > 1e-6:
            if cur:
                paths.append(cur)
            cur = [start]
        if kind == "l":
            end = (it[2].x, it[2].y)
            cur.append(end)
        elif kind == "c":
            pts = [(p.x, p.y) for p in it[1:5]]
            flatten_cubic(pts[0], pts[1], pts[2], pts[3], cur)
            end = pts[3]
        else:
            end = start
        last = end
    if cur:
        paths.append(cur)
    return paths


def signed_area(ring):
    a = 0.0
    for (x0, y0), (x1, y1) in zip(ring, ring[1:] + ring[:1]):
        a += x0 * y1 - x1 * y0
    return a / 2


def fill_geometry(rings, even_odd):
    polys = []
    for r in rings:
        if len(r) < 3:
            continue
        p = Polygon(r)
        if not p.is_valid:
            p = shapely.make_valid(p)
        if p.is_empty or p.area <= 0:
            continue
        polys.append((r, p))
    if not polys:
        return None
    if even_odd:
        g = polys[0][1]
        for _, p in polys[1:]:
            g = shapely.symmetric_difference(g, p)
        return g
    polys.sort(key=lambda rp: -abs(signed_area(rp[0])))
    sign = math.copysign(1, signed_area(polys[0][0]))
    pos = [p for r, p in polys if math.copysign(1, signed_area(r)) == sign]
    neg = [p for r, p in polys if math.copysign(1, signed_area(r)) != sign]
    g = shapely.union_all(pos)
    if neg:
        g = shapely.difference(g, shapely.union_all(neg))
    return g


def stroke_geometry(rings, width, cap, join, closed):
    caps = {0: "flat", 1: "round", 2: "square"}
    joins = {0: "mitre", 1: "round", 2: "bevel"}
    parts = []
    for r in rings:
        if len(r) < 2:
            if len(r) == 1 and cap in (1, 2):
                parts.append(shapely.Point(r[0]).buffer(width / 2, quad_segs=QSEG))
            continue
        if closed and len(r) >= 3:
            line = LinearRing(r)
        else:
            line = LineString(r)
        parts.append(line.buffer(width / 2, quad_segs=QSEG, cap_style=caps.get(cap, "round"),
                                 join_style=joins.get(join, "round"), mitre_limit=10))
    if not parts:
        return None
    return shapely.union_all(parts)


def build(d, kind):
    rings = subpaths(d.get("items") or [])
    if kind == "f":
        return fill_geometry(rings, d.get("even_odd", False))
    lc = d.get("lineCap") or (1,)
    cap = lc[0] if isinstance(lc, (tuple, list)) else lc
    return stroke_geometry(rings, d["width"], cap, d.get("lineJoin") or 1, bool(d.get("closePath")))


def refined_distance(ra, rb):
    """Distance of two grobs from their drawings flattened to FINE pt."""
    global FLAT, QSEG
    old = (FLAT, QSEG)
    FLAT, QSEG = FINE, 256
    try:
        ga = shapely.union_all([g for g in (build(d, k) for d, k in ra) if g is not None and not g.is_empty])
        gb = shapely.union_all([g for g in (build(d, k) for d, k in rb) if g is not None and not g.is_empty])
        if ga.is_empty or gb.is_empty:
            return None, 0.0
        dd = shapely.distance(ga, gb)
        area = shapely.intersection(ga, gb).area if dd == 0 else 0.0
        return dd, area
    finally:
        FLAT, QSEG = old


def color_id(c):
    if c is None:
        return None
    r, g, b = (int(round(v * 255)) for v in c[:3])
    return (r << 16) | (g << 8) | b


def read_table(path):
    grobs, pieces, insts, rel = {}, {}, {}, defaultdict(set)
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            t = line.rstrip("\n").split("\t")
            if t[0] == "G":
                grobs[int(t[1])] = {"name": t[2], "inst": int(t[3]), "staff": int(t[4]), "origin": t[5]}
            elif t[0] == "S":
                pieces[int(t[1])] = {"staff": int(t[2]), "inst": int(t[3]), "sys": int(t[4]),
                                     "rely": float(t[5]), "ss": float(t[6]), "lines": int(t[7])}
            elif t[0] == "I":
                insts[int(t[1])] = float(t[2])
            elif t[0] == "R":
                a, b = int(t[2]), int(t[3])
                rel[t[1]].add((a, b))
    return grobs, pieces, insts, rel


def main():
    pdf, table, report = sys.argv[1:4]
    grobs, pieces, insts, rel = read_table(table)
    main_lw = max(insts.values()) if insts else 0
    incipit_inst = {i for i, lw in insts.items() if lw < 0.5 * main_lw}
    stem_heads = rel["stem-head"]
    stem_flag = rel["stem-flag"]
    beam_stem = rel["beam-stem"]
    slur_end = rel["slur-end"]
    mod_clef = rel["mod-clef"]
    heads_of_stem = defaultdict(set)
    for s, h in stem_heads:
        heads_of_stem[s].add(h)
    stem_of_head = {}
    for s, h in stem_heads:
        stem_of_head[h] = s

    def info(i):
        if i in grobs:
            return grobs[i]
        if i in pieces:
            p = pieces[i]
            return {"name": "StaffSymbol", "inst": p["inst"], "staff": p["staff"], "origin": "-"}
        if i == 0:
            return {"name": "Markup", "inst": 0, "staff": -1, "origin": "-"}
        return {"name": "Unknown", "inst": 0, "staff": -2, "origin": "-"}

    def inherent(a, b, ga, gb):
        na, nb = ga["name"], gb["name"]
        if nb < na or (nb == na and b < a):
            a, b, ga, gb, na, nb = b, a, gb, ga, nb, na
        same_staff = ga["staff"] == gb["staff"] and ga["staff"] > 0 and ga["inst"] == gb["inst"]
        if na == "StaffSymbol" or nb == "StaffSymbol":
            other, on = (gb, nb) if na == "StaffSymbol" else (ga, na)
            if na == nb:
                return False
            if on in STAFF_CONNECTORS:
                return True
            if on in IN_STAFF and same_staff:
                return True
            return False  # digits inside the staff are decided by geometry later
        if "LedgerLineSpanner" in (na, nb):
            other = nb if na == "LedgerLineSpanner" else na
            return other in ("NoteHead", "Stem") and same_staff
        if (na, nb) == ("NoteHead", "Stem"):
            return (b, a) in stem_heads
        if (na, nb) == ("Flag", "Stem"):
            return (b, a) in stem_flag
        if (na, nb) == ("Beam", "Stem"):
            return (a, b) in beam_stem
        if na in ("PhrasingSlur", "Slur") and nb == "Stem":
            return (a, b) in slur_end
        if nb in ("PhrasingSlur", "Slur") and na == "Stem":
            return (b, a) in slur_end
        if (na, nb) == ("NoteHead", "NoteHead"):
            sa, sb = stem_of_head.get(a), stem_of_head.get(b)
            return sa is not None and sa == sb
        if (na, nb) == ("BarLine", "SpanBar"):
            return True
        if na == "SystemStartBar" and nb == "SystemStartBar":
            return True
        return False

    doc = fitz.open(pdf)
    out = {"pages": len(doc), "size": [round(doc[0].rect.width, 2), round(doc[0].rect.height, 2)] if len(doc) else None,
           "contacts": [], "near": [], "systems": [], "overrun": [], "edge": [], "sig": [], "heads": [],
           "unknown_colors": 0, "debug": []}
    for pno in range(len(doc)):
        page = doc[pno]
        W, H = page.rect.width, page.rect.height
        geoms, gid, raw = [], [], []
        for d in page.get_drawings():
            items = d.get("items") or []
            if not items:
                continue
            rings = subpaths(items)
            t = d.get("type") or ""
            if "f" in t and d.get("fill") is not None:
                cid = color_id(d["fill"])
                if cid != 0xFFFFFF:
                    g = fill_geometry(rings, d.get("even_odd", False))
                    if g is not None and not g.is_empty:
                        geoms.append(g)
                        gid.append(cid)
                        raw.append((d, "f"))
            if "s" in t and d.get("color") is not None and (d.get("width") or 0) > 0:
                cid = color_id(d["color"])
                if cid != 0xFFFFFF:
                    lc = d.get("lineCap") or (1,)
                    cap = lc[0] if isinstance(lc, (tuple, list)) else lc
                    g = stroke_geometry(rings, d["width"], cap, d.get("lineJoin") or 1,
                                        bool(d.get("closePath")))
                    if g is not None and not g.is_empty:
                        geoms.append(g)
                        gid.append(cid)
                        raw.append((d, "s"))
        ntext = sum(len(b.get("lines", [])) for b in page.get_text("rawdict").get("blocks", []) if b.get("type") == 0)
        cols = defaultdict(int)
        for c in gid:
            cols[info(c)["name"]] += 1
        out["debug"].append({"page": pno + 1, "geoms": len(geoms), "text_lines": ntext, "names": dict(cols)})
        if not geoms:
            out["sig"].append("")
            continue
        garr = np.array(geoms, dtype=object)
        gid = np.array(gid)
        bounds = shapely.bounds(garr)
        # Page signature without colors
        sig = hashlib.sha1()
        for bb in sorted(tuple(round(v, 2) for v in b) for b in bounds):
            sig.update(repr(bb).encode())
        out["sig"].append(sig.hexdigest()[:16])
        unk = {int(i) for i in set(gid.tolist()) if i != 0 and i not in grobs and i not in pieces}
        out["unknown_colors"] += len(unk)
        # Ink past the paper edge
        for k in np.nonzero((bounds[:, 0] < -0.01) | (bounds[:, 1] < -0.01) | (bounds[:, 2] > W + 0.01) | (bounds[:, 3] > H + 0.01))[0]:
            out["edge"].append({"page": pno + 1, "name": info(int(gid[k]))["name"], "bounds": [round(v, 2) for v in bounds[k]]})
        # Note heads by origin
        heads = []
        for k in range(len(garr)):
            g = info(int(gid[k]))
            if g["name"] == "NoteHead" and g["inst"] not in incipit_inst:
                c = garr[k].centroid
                heads.append((g["origin"], round(c.x, 3), round(c.y, 3)))
        out["heads"].append(heads)
        head_pts = np.array([[h[1], h[2]] for h in heads]) if heads else None
        # Staves and systems
        staff_parts = defaultdict(list)
        for k in range(len(garr)):
            i = int(gid[k])
            if i in pieces:
                staff_parts[i].append(bounds[k])
        staves = []
        for pid, bl in staff_parts.items():
            p = pieces[pid]
            if p["inst"] in incipit_inst:
                continue
            ys = sorted((b[1] + b[3]) / 2 for b in bl)
            n = len(ys)
            spacing = (ys[-1] - ys[0]) / (n - 1) if n > 1 else 0
            staves.append({"pid": pid, "sys": p["sys"], "mid": (ys[0] + ys[-1]) / 2, "top": ys[0], "bot": ys[-1],
                           "spacing": spacing, "rel_ss": p["ss"], "x0": min(b[0] for b in bl),
                           "x1": max(b[2] for b in bl), "lines": n, "staff": p["staff"]})
        bysys = defaultdict(list)
        for s in staves:
            bysys[s["sys"]].append(s)
        systems = []
        for sysn, ss in bysys.items():
            ss.sort(key=lambda s: s["mid"])
            systems.append({"sys": sysn, "staves": ss, "top": ss[0]["top"], "bot": ss[-1]["bot"],
                            "x1": max(s["x1"] for s in ss), "x0": min(s["x0"] for s in ss)})
        systems.sort(key=lambda s: s["top"])
        for s in systems:
            out["systems"].append({"page": pno + 1, "sys": s["sys"],
                                   "mids": [round(t["mid"], 3) for t in s["staves"]],
                                   "tops": [round(t["top"], 3) for t in s["staves"]],
                                   "bots": [round(t["bot"], 3) for t in s["staves"]],
                                   "nlines": [t["lines"] for t in s["staves"]],
                                   "spacing": [round(t["spacing"], 4) for t in s["staves"]],
                                   "rel_ss": [t["rel_ss"] for t in s["staves"]],
                                   "staff": [t["staff"] for t in s["staves"]],
                                   "x0": round(s["x0"], 2), "x1": round(s["x1"], 2)})
        # Overruns: colored ink right of the staves of its system
        if systems:
            for k in range(len(garr)):
                i = int(gid[k])
                if i == 0 or i in pieces:
                    continue
                g = info(i)
                if g["inst"] in incipit_inst:
                    continue
                cy = (bounds[k][1] + bounds[k][3]) / 2
                best = min(systems, key=lambda s: 0 if s["top"] <= cy <= s["bot"] else min(abs(cy - s["top"]), abs(cy - s["bot"])))
                ex = bounds[k][2] - best["x1"]
                if ex > 0.01:
                    out["overrun"].append({"page": pno + 1, "name": g["name"], "origin": g["origin"],
                                           "excess": round(ex, 3), "sys": best["sys"]})
        # Contacts
        tree = shapely.STRtree(garr)
        boxes = shapely.box(bounds[:, 0] - NEAR, bounds[:, 1] - NEAR, bounds[:, 2] + NEAR, bounds[:, 3] + NEAR)
        qa, qb = tree.query(boxes)
        keep = (qa < qb) & (gid[qa] != gid[qb])
        qa, qb = qa[keep], qb[keep]
        decide = {}
        sel = np.zeros(len(qa), dtype=bool)
        for n, (x, y) in enumerate(zip(gid[qa].tolist(), gid[qb].tolist())):
            key = (x, y) if x < y else (y, x)
            v = decide.get(key)
            if v is None:
                v = not inherent(key[0], key[1], info(key[0]), info(key[1]))
                decide[key] = v
            sel[n] = v
        qa, qb = qa[sel], qb[sel]
        if len(qa):
            dist = shapely.distance(garr[qa], garr[qb])
            best = {}
            for x, y, dd in zip(qa.tolist(), qb.tolist(), dist.tolist()):
                if dd >= NEAR:
                    continue
                i, j = int(gid[x]), int(gid[y])
                key = (i, j) if i < j else (j, i)
                if key not in best or dd < best[key][0]:
                    best[key] = (dd, x, y)
            byid = defaultdict(list)
            for k2 in range(len(garr)):
                byid[int(gid[k2])].append(k2)
            for (i, j), (dd0, x, y) in best.items():
                gi, gj = info(i), info(j)
                dd, area = refined_distance([raw[k2] for k2 in byid[i]], [raw[k2] for k2 in byid[j]])
                if dd is None or dd >= REPORT:
                    continue
                if dd == 0:
                    inter = shapely.intersection(garr[x], garr[y])
                    pt = inter.representative_point() if not inter.is_empty else shapely.shortest_line(garr[x], garr[y]).centroid
                else:
                    pt = shapely.shortest_line(garr[x], garr[y]).centroid
                # Digits inside a staff and staff lines: exempt unless the
                # digit touches an outer line from outside (tuplet numbers)
                names = {gi["name"], gj["name"]}
                if "StaffSymbol" in names and names & DIGITS_IN_STAFF:
                    sid = i if gi["name"] == "StaffSymbol" else j
                    other = y if sid == i else x
                    st = next((s for s in staves if s["pid"] == sid), None)
                    if st is not None:
                        ob = bounds[other]
                        tol = st["spacing"] * 0.05
                        inside = ob[1] > st["top"] - tol and ob[3] < st["bot"] + tol
                        if inside and not (gi["name"] == "TupletNumber" or gj["name"] == "TupletNumber"):
                            continue
                        if inside:
                            # Tuplet number wholly inside, touching inner lines only
                            touches_outer = abs(ob[1] - st["top"]) < st["spacing"] * 0.3 or abs(ob[3] - st["bot"]) < st["spacing"] * 0.3
                            if not touches_outer:
                                continue
                nearest = "-"
                if head_pts is not None:
                    dd2 = (head_pts[:, 0] - pt.x) ** 2 + (head_pts[:, 1] - pt.y) ** 2
                    nearest = heads[int(np.argmin(dd2))][0]
                rec = {"page": pno + 1, "a": gi["name"], "b": gj["name"], "oa": gi["origin"], "ob": gj["origin"],
                       "near_head": nearest, "x": round(pt.x, 2), "y": round(pt.y, 2), "d": round(dd, 6),
                       "area": round(area, 7), "d0": round(dd0, 5),
                       "ida": i, "idb": j}
                if gi["name"] > gj["name"]:
                    rec["a"], rec["b"], rec["oa"], rec["ob"] = gj["name"], gi["name"], gj["origin"], gi["origin"]
                (out["contacts"] if dd == 0 else out["near"]).append(rec)
    with open(report, "w", encoding="utf-8") as f:
        json.dump(out, f)


if __name__ == "__main__":
    main()
