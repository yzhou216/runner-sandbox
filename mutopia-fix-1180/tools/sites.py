# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# sites.py KEY:TSV:BARLOG... : cluster scan.py hits of local point-and-click
# builds into sites (same PDF and page, boxes within 6 pt), and print for
# each site its classes, glyph names, largest area, box, the bars and grobs
# of the point-and-click links within 3 pt of the box, and lines of
# appearance code at or up to 3 lines before each linked line.
import sys, re, urllib.parse, collections, os
import pymupdf
SKIP = re.compile(r"glyph:TxT|arpeggio|trill_element")
CODE = re.compile(r"offset|padding|\\shape|positions|self-alignment|force-hshift|extra-|\\once|\\override|\\tweak|\\dyn\b|direction|staff-position|outside-staff|[Ss]hift|\\adjust")
docs, files = {}, {}
def lines(p):
    if p not in files:
        try: files[p] = open(p, encoding="utf-8", errors="replace").read().split("\n")
        except OSError: files[p] = []
    return files[p]
for spec in sys.argv[1:]:
    key, tsv, barlog, srcdir = spec.split(":")
    import subprocess
    names = subprocess.run([sys.executable, "-I", os.path.join(os.path.dirname(os.path.abspath(__file__)), "defs.py"), srcdir], capture_output=True, text=True).stdout.strip()
    names = [n for n in names.split("|") if n]
    cre = re.compile(r"\\(" + "|".join(map(re.escape, names)) + r")\b") if names else re.compile("(?!)")
    bars = collections.defaultdict(set)
    for l in open(barlog):
        f = l.rstrip("\n").split("\t")
        try:
            loc = f[3].rsplit(":", 2)
            bars[(loc[0], int(loc[1]), int(loc[2]))].add((int(f[1]), f[4]))
        except (ValueError, IndexError):
            continue
    hits = []
    for l in open(tsv):
        f = l.rstrip("\n").split("\t")
        if len(f) < 6 or SKIP.search(f[2] + "|" + f[5]): continue
        x0, y0, x1, y1 = map(float, f[4].split(","))
        hits.append([f[0], int(f[1][1:]), f[2].replace("glyph:", ""), float(f[3]), [x0, y0, x1, y1], f[5]])
    sites = []
    for h in hits:
        for s in sites:
            if s["pdf"] == h[0] and s["page"] == h[1] and h[4][0] < s["bb"][2] + 6 and h[4][2] > s["bb"][0] - 6 and h[4][1] < s["bb"][3] + 6 and h[4][3] > s["bb"][1] - 6:
                s["cls"].add(h[2]); s["names"].add(h[5][:40]); s["area"] = max(s["area"], h[3])
                s["bb"] = [min(s["bb"][0], h[4][0]), min(s["bb"][1], h[4][1]), max(s["bb"][2], h[4][2]), max(s["bb"][3], h[4][3])]
                break
        else:
            sites.append({"pdf": h[0], "page": h[1], "cls": {h[2]}, "names": {h[5][:40]}, "area": h[3], "bb": list(h[4])})
    for s in sites:
        if s["pdf"] not in docs: docs[s["pdf"]] = pymupdf.open(s["pdf"])
        pg = docs[s["pdf"]][s["page"] - 1]
        r = pymupdf.Rect(s["bb"][0] - 3, s["bb"][1] - 3, s["bb"][2] + 3, s["bb"][3] + 3)
        ls = set()
        for lk in pg.get_links():
            if lk["from"].intersects(r):
                m = re.match(r"textedit://(.*):(\d+):(\d+):\d+$", urllib.parse.unquote(lk.get("uri", "")))
                if m: ls.add((m.group(1), int(m.group(2)), int(m.group(3))))
        b = sorted({bb for l in ls for bb in bars.get(l, ())})
        code = set()
        for p, n, c in ls:
            L = lines(p)
            for k in range(max(1, n - 3), min(len(L), n) + 1):
                if CODE.search(L[k - 1]) or cre.search(L[k - 1]): code.add(f"{os.path.basename(p)}:{k}: {L[k - 1].strip()[:90]}")
        paper = "a4" if "a4" in os.path.basename(s["pdf"]) else "letter"
        barnums = sorted({x for x, _ in b})
        grobs = sorted({g for _, g in b})
        print(f"{key}\t{paper}\tp{s['page']}\t{'+'.join(sorted(s['cls']))}\t{s['area']:.2f}\t{','.join(f'{v:.0f}' for v in s['bb'])}\tbars={','.join(map(str, barnums))}\t{' '.join(grobs)[:80]}\t{' | '.join(sorted(s['names']))[:80]}")
        for c in sorted(code): print(f"\t\tcode {c}")
