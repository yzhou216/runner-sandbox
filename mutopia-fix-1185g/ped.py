# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Toe and heel marks of the pedal in LilyPond PDFs, in reading order: for
# each mark, the page, the system, the staff of the system it belongs to
# (counted from the top) and the number of staves of the system, its side
# of that staff, the glyph, its x, its distance from the staff in staff
# spaces, and the point-and-click link of the source that meets it, if
# any.  Pages whose staff lines run up and down, landscape music drawn
# sideways or on a page that /Rotate turns, are read turned a quarter turn,
# as rotscan.py turns them.
# Usage: ped.py COLLIDE.PY PDF...
import importlib.util, os, re, sys
import pymupdf

spec = importlib.util.spec_from_file_location("collide", sys.argv[1])
collide = importlib.util.module_from_spec(spec)
spec.loader.exec_module(collide)


def sideways(drawings):
    v = h = 0
    for d in drawings:
        for it in d["items"]:
            if it[0] == "l":
                p, q = it[1], it[2]
                if abs(p.x - q.x) < 0.01 and abs(q.y - p.y) > 100: v += 1
                if abs(p.y - q.y) < 0.01 and abs(q.x - p.x) > 100: h += 1
            elif it[0] == "re":
                r = it[1]
                if r.height > 100 and r.width < 0.6: v += 1
                if r.width > 100 and r.height < 0.6: h += 1
    return v > h


def turn(H):
    def pt(p):
        return pymupdf.Point(H - p.y, p.x)

    def rect(r):
        return pymupdf.Rect(H - r.y1, r.x0, H - r.y0, r.x1)
    return pt, rect


def turned_drawings(drawings, pt, rect):
    out = []
    for d in drawings:
        items = []
        for it in d["items"]:
            if it[0] == "l":
                items.append(("l", pt(it[1]), pt(it[2])))
            elif it[0] == "re":
                items.append(("re", rect(it[1])) + tuple(it[2:]))
        out.append({"items": items})
    return out


def verticals(drawings):
    out = []
    for d in drawings:
        for it in d["items"]:
            if it[0] == "l":
                p, q = it[1], it[2]
                if abs(p.x - q.x) < 0.01 and abs(q.y - p.y) > 5:
                    out.append((p.x, min(p.y, q.y), max(p.y, q.y)))
            elif it[0] == "re":
                r = it[1]
                if r.width < 1.5 and r.height > 5:
                    out.append(((r.x0 + r.x1) / 2, r.y0, r.y1))
    return out


def systems(staves, lines):
    # Staves joined by the line at the start of a system, as LilyPond
    # draws it at the left end of the staff lines; a staff that no such
    # line joins to another is a system of its own
    staves = sorted(staves)
    out, used = [], set()
    for i, s in enumerate(staves):
        if i in used:
            continue
        spans = [(y0, y1) for x, y0, y1 in lines
                 if abs(x - s[3]) < 1.5 and y0 <= s[0] + 0.5 and y1 >= s[1] - 0.5]
        y1 = max((b for a, b in spans), default=s[1])
        group = [j for j, t in enumerate(staves) if j not in used and t[0] >= s[0] - 0.5
                 and t[1] <= y1 + 0.5 and abs(t[3] - s[3]) < 1.5]
        used.update(group)
        out.append([staves[j] for j in group])
    return out


def short(uri):
    m = re.match(r"textedit://(.*):(\d+):(\d+):(\d+)$", uri)
    return f"{os.path.basename(m.group(1))}:{m.group(2)}:{m.group(3)}" if m else ""


def main():
    for path in sys.argv[2:]:
        cache = {}
        doc = pymupdf.open(path)
        n = 0
        for page in doc:
            drawings = page.get_drawings()
            H = page.mediabox.height
            if sideways(drawings):
                pt, rect = turn(H)
            else:
                pt, rect = (lambda p: p), (lambda r: r)
            turned = turned_drawings(drawings, pt, rect)
            staves = collide.staff_lines(turned)
            syss = systems(staves, verticals(turned))
            links = [(rect(pymupdf.Rect(l["from"])), short(l.get("uri", ""))) for l in page.get_links()
                     if l.get("uri", "").startswith("textedit:")]
            rows = []
            for g in collide.glyphs(doc, page, cache):
                if "pedaltoe" not in g["name"] and "pedalheel" not in g["name"]:
                    continue
                r = rect(g["rect"]); cx = (r.x0 + r.x1) / 2; cy = (r.y0 + r.y1) / 2
                best = None
                for si, sy in enumerate(syss):
                    for ti, (top, bot, dd, x0, x1) in enumerate(sy):
                        if not (x0 - 5 <= cx <= x1 + 5):
                            continue
                        dist = top - cy if cy < top else (cy - bot if cy > bot else 0)
                        if best is None or dist < best[0]:
                            side = "above" if cy < top else ("below" if cy > bot else "inside")
                            best = (dist, si, ti, len(sy), side, dd)
                link = " ".join(sorted({u for lr, u in links if lr.intersects(r)}))
                if best is None:
                    rows.append((page.number + 1, 0, 0, 0, "?", g["name"], round(cx, 1), "", link))
                    continue
                dist, si, ti, nst, side, dd = best
                top, bot = syss[si][-1][0], syss[si][-1][1]
                pside = "above" if cy < top else ("below" if cy > bot else "inside")
                rows.append((page.number + 1, si + 1, ti + 1, nst, side, g["name"], round(cx, 1),
                             round(dist / dd, 2), link, pside))
            rows.sort(key=lambda t: (t[0], t[1], t[6]))
            for t in rows:
                n += 1
                print(os.path.basename(path), n, *t, sep="\t")


main()
