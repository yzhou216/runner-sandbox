# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Staves and systems of each page of a LilyPond PDF, with the gaps between
# staves of one system and between systems, in staff spaces of the page's
# largest staff.  A staff is five horizontal lines with the same ends and
# equal spacing; staves joined by a vertical line (a bar line or the system
# start bar) belong to one system.
import sys, collections, zipfile, io, pymupdf

def hsegs(page):
    out = []
    for d in page.get_drawings():
        for it in d["items"]:
            if it[0] == "l":
                p, q = it[1], it[2]
                if abs(p.y - q.y) < 0.01 and abs(q.x - p.x) > 40:
                    out.append(((p.y + q.y) / 2, min(p.x, q.x), max(p.x, q.x)))
            elif it[0] == "re":
                r = it[1]
                if r.height < 0.6 and r.width > 40:
                    out.append(((r.y0 + r.y1) / 2, r.x0, r.x1))
    return out

def vsegs(page):
    out = []
    for d in page.get_drawings():
        for it in d["items"]:
            if it[0] == "l":
                p, q = it[1], it[2]
                if abs(p.x - q.x) < 0.01 and abs(q.y - p.y) > 3:
                    out.append((p.x, min(p.y, q.y), max(p.y, q.y)))
            elif it[0] == "re":
                r = it[1]
                if r.width < 2.5 and r.height > 3:
                    out.append(((r.x0 + r.x1) / 2, r.y0, r.y1))
    return out

def staves(page):
    groups = collections.defaultdict(set)
    for y, x0, x1 in hsegs(page):
        groups[(round(x0), round(x1))].add(round(y, 2))
    res = []
    for (x0, x1), ys in groups.items():
        ys = sorted(ys)
        used = set()
        for i, y in enumerate(ys):
            if y in used:
                continue
            for z in ys[i + 1:]:
                d = z - y
                if d > 12:
                    break
                if d < 2:
                    continue
                run = [y + k * d for k in range(5)]
                hits = [next((w for w in ys if abs(w - r) < 0.06), None) for r in run]
                if all(h is not None for h in hits):
                    res.append((hits[0], hits[4], d, x0))
                    used.update(hits)
                    break
    return sorted(res)

def systems(page, st):
    vs = vsegs(page)
    groups = [[0]]
    for k in range(1, len(st)):
        top, bot = st[k - 1][1], st[k][0]
        if any(y0 <= top + 0.5 and y1 >= bot - 0.5 for x, y0, y1 in vs):
            groups[-1].append(k)
        else:
            groups.append([k])
    return groups

def report(name, doc):
    print(f"{name}: {len(doc)} pages, {doc[0].rect.width:.0f}x{doc[0].rect.height:.0f} pt")
    for n, page in enumerate(doc, 1):
        st = staves(page)
        if not st:
            print(f"  p{n}: no staves")
            continue
        sp = max(s[2] for s in st)
        gs = systems(page, st)
        within = [" ".join(f"{(st[g[j+1]][0] - st[g[j]][1]) / sp:.2f}" for j in range(len(g) - 1)) for g in gs]
        between = [(st[gs[k + 1][0]][0] - st[gs[k][-1]][1]) / sp for k in range(len(gs) - 1)]
        sizes = ",".join(str(len(g)) for g in gs)
        small = sorted(set(round(s[2], 2) for s in st))
        print(f"  p{n}: ss={'/'.join(f'{v:.2f}' for v in small)}pt systems={len(gs)} staves={sizes} top={st[0][0]/sp:.1f} bottom={(page.rect.height - st[-1][1])/sp:.1f}"
              f" | within [{' | '.join(within)}] | between [{' '.join(f'{b:.2f}' for b in between)}]")

if __name__ == "__main__":
  for arg in sys.argv[1:]:
    if arg.endswith(".zip"):
        with zipfile.ZipFile(arg) as z:
            for m in sorted(z.namelist()):
                if m.endswith(".pdf"):
                    report(f"{arg.split('/')[-1]}:{m}", pymupdf.open(stream=z.read(m), filetype="pdf"))
    else:
        report(arg.split("/")[-1], pymupdf.open(arg))
