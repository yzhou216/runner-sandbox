# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Staff, staff-group, and system gaps of each page, in PDF points, against
# their natural values at a staff size.  Usage:
#   gaps.py [--kv] [-v] SIZE PDF|ZIP::MEMBER...
# With --kv, staves are named from the short instrument names of KV495
# and each gap between staves of different innermost groups counts as a
# staff-group gap (natural basic-distance 10.5), others as staff gaps (9).
# Without --kv, every gap inside a system counts as a staff gap.
import sys, zipfile, pymupdf

args = [a for a in sys.argv[1:] if not a.startswith("-")]
kv = "--kv" in sys.argv
verbose = "-v" in sys.argv
size = float(args[0])
bp = 72 / 72.27
ss = size / 4
nat = {"S": (9 - 4) * ss * bp, "G": (10.5 - 4) * ss * bp, "Y": (12 - 4) * ss * bp}
TOL = 0.05


def lines(page):
    hs, vs = [], []
    for d in page.get_drawings():
        for it in d["items"]:
            if it[0] == "l":
                p, q = it[1], it[2]
                if abs(p.y - q.y) < 0.01 and abs(q.x - p.x) > 50:
                    hs.append((p.y, min(p.x, q.x)))
            elif it[0] == "re":
                r = it[1]
                if r.height < 1 and r.width > 50:
                    hs.append(((r.y0 + r.y1) / 2, r.x0))
                elif r.width < 1.5 and r.height > 15:
                    vs.append((r.x0, r.y0, r.y1))
    return hs, vs


def staves(hs):
    ys = sorted(set(round(y, 3) for y, _ in hs))
    xs = {}
    for y, x in hs:
        y = round(y, 3)
        xs[y] = min(x, xs.get(y, 1e9))
    out, i = [], 0
    while i + 4 < len(ys):
        g = ys[i:i + 5]
        d = [g[k + 1] - g[k] for k in range(4)]
        if max(d) - min(d) < 0.3 and max(d) < 8:
            out.append((g[0], g[4], min(xs[v] for v in g)))
            i += 5
        else:
            i += 1
    return out


def systems(st, vs):
    groups, used = [], set()
    for x0, y0, y1 in sorted(vs, key=lambda v: v[1]):
        mem = [k for k, s in enumerate(st)
               if s[0] >= y0 - 0.5 and s[1] <= y1 + 0.5 and abs(s[2] - x0) < 3]
        if len(mem) >= 2 and not used.intersection(mem):
            groups.append(mem)
            used.update(mem)
    groups += [[k] for k in range(len(st)) if k not in used]
    return sorted(groups)


SHORT = {"Ob.": "Ob", "Hns.": "Hns", "Hn.": "Hn", "Vl.I": "V1",
         "Vl.II": "V2", "Vla.": "Va", "B.": "B"}
INNER = {"Ob": 1, "Hns": 2, "Hn": 2, "V1": 3, "V2": 3, "Va": 4, "B": 4}


def names(page, st):
    words = [w for w in page.get_text("words") if w[4] in SHORT]
    out = []
    for top, bot, left in st:
        cand = [w for w in words if w[2] <= left + 1
                and top - ss * bp <= (w[1] + w[3]) / 2 <= bot + ss * bp]
        out.append(SHORT[cand[0][4]] if len(cand) == 1 else "?")
    return out


def report(name, data):
    doc = pymupdf.open(stream=data, filetype="pdf")
    bad = []
    for n, page in enumerate(doc, 1):
        hs, vs = lines(page)
        st = staves(hs)
        if not st:
            continue
        gr = systems(st, vs)
        nm = names(page, st) if kv else ["?"] * len(st)
        if kv:
            # First systems of a movement carry the long names: all 7 staves
            for g in gr:
                if len(g) == 7 and all(nm[k] == "?" for k in g):
                    for k, x in zip(g, ["Ob", "Hns", "Hn", "V1", "V2", "Va", "B"]):
                        nm[k] = x
        gaps = {"S": [], "G": [], "Y": []}
        for g in gr:
            for k in g[:-1]:
                kind = "S"
                if kv:
                    a, b = nm[k], nm[k + 1]
                    if "?" in (a, b):
                        kind = "?"
                    elif INNER[a] != INNER[b]:
                        kind = "G"
                gaps.setdefault(kind, []).append(st[k + 1][0] - st[k][1])
        gaps["Y"] = [st[gr[j + 1][0]][0] - st[gr[j][-1]][1] for j in range(len(gr) - 1)]
        low = {k: min(v) for k, v in gaps.items() if v and k in nat and min(v) < nat[k] - TOL}
        mins = " ".join("%s=%.2f" % (k, min(v)) for k, v in gaps.items() if v)
        if verbose:
            print("  p%d %s %s" % (n, "".join(x[0] if x != "?" else "?" for x in nm) if kv else "", mins))
        if low:
            bad.append("p%d(%s)" % (n, " ".join("%s=%.2f" % kv_ for kv_ in sorted(low.items()))))
    print("%s: %d pages, compressed: %s" % (name, len(doc), " ".join(bad) or "none"))


print("natural staff %.2f, staff-group %.2f, system %.2f" % (nat["S"], nat["G"], nat["Y"]))
import re
def label(path):
    m = re.search(r"/(x[0-9]+/[^/]+)/", path)
    return (m.group(1) if m else "") + ":" + path.rsplit("/", 1)[-1].replace("MozartHornConcerto4-", "")
for path in args[1:]:
    if "::" in path:
        z, m = path.split("::")
        report(label(z) + "::" + m, zipfile.ZipFile(z).read(m))
    else:
        report(label(path), open(path, "rb").read())
