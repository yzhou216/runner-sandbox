# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Contacts whose source line carries appearance code
import sys, re, os, collections
exec(open(sys.argv[1]).read().split("rows = collections")[0])   # LANDSCAPE and artifact() from real.py
roots = sys.argv[2].split(":")
files = {}
for root in roots:
    for dp, dn, fn in os.walk(root):
        for f in fn:
            if f.endswith((".ly", ".ily")):
                p = os.path.join(dp, f); files.setdefault(f, []).append(p)
cache = {}
def lines_of(p):
    if p not in cache:
        try: cache[p] = open(p, encoding="utf-8", errors="replace").read().split("\n")
        except Exception: cache[p] = []
    return cache[p]
def resolve(ref):
    path = ref
    base = os.path.basename(path)
    cands = files.get(base, [])
    if not cands: return None
    best = max(cands, key=lambda c: len(os.path.commonprefix([c[::-1], path[::-1]])))
    return best
APP = re.compile(r"extra-offset|\\override|\\once|\\tweak|\\(stem|slur|tie|phrasingSlur|tuplet|dynamic|dots)(Up|Down)|\\voice(One|Two|Three|Four)|\\shift(On|Off|Only)|[_^]\\markup|[_^]\"|\\(raise|lower)\b|\\translate|\\hspace|X-offset|Y-offset")
def macros(p):
    ls = lines_of(p); out = set()
    for l in ls:
        m = re.match(r"\s*([A-Za-z]+)\s*=\s*\{?\s*(\\once\s*)?\\(override|revert|set|tweak|stem|slur|tie|voice)", l)
        if m: out.add(m.group(1))
    return out
mcache = {}
def flagged(p, n):
    ls = lines_of(p)
    if not (0 < n <= len(ls)): return None
    l = ls[n - 1]
    if p not in mcache: mcache[p] = macros(p)
    hits = [m.group(0) for m in APP.finditer(l)]
    hits += ["\\" + m for m in mcache[p] if re.search(r"\\" + m + r"\b", l)]
    # persistent extra-offset or direction override above, not yet reverted
    for k in range(n - 1, max(0, n - 40), -1):
        s = ls[k - 1]
        mo = re.search(r"\\override\s+([\w.]+)\s*(#')?\.?(extra-offset|direction)", s)
        if mo and "\\once" not in s:
            grob = mo.group(1)
            rev = any(re.search(r"\\revert\s+" + re.escape(grob), ls[j - 1]) for j in range(k + 1, n))
            if not rev: hits.append(f"[{k}] " + s.strip()[:80])
            break
    return hits
out = collections.defaultdict(list)
for path in sys.argv[3:]:
    rotated = "rot" in path
    for line in open(path):
        c = line.rstrip("\n").split("\t")
        pdf = c[0].split("/")[-1]
        if not rotated and any(pdf.startswith(x) for x in LANDSCAPE): continue
        names = re.sub(r"\((Emmentaler|TeXGyre)[^)]*\)", "", c[5])
        if artifact(c[0], c[2], names, rotated): continue
        refs = c[6].split() if len(c) > 6 else []
        for ref in refs:
            m = re.match(r"(.*):(\d+):(\d+)$", ref)
            if not m: continue
            p = resolve(m.group(1))
            if not p: continue
            h = flagged(p, int(m.group(2)))
            if h:
                out[pdf].append((c[1], c[2], c[3], names, f"{os.path.basename(p)}:{m.group(2)}", " ; ".join(sorted(set(h)))[:160], lines_of(p)[int(m.group(2)) - 1].strip()[:110]))
for pdf in sorted(out):
    print(f"== {pdf}: {len(out[pdf])} flagged contacts")
    seen = collections.Counter((r[4], r[3]) for r in out[pdf])
    for r in sorted(set(out[pdf]), key=lambda r: (r[4], r[0])):
        pass
    groups = collections.defaultdict(list)
    for r in out[pdf]: groups[(r[4], r[5], r[6])].append(r)
    for (loc, code, src), rs in sorted(groups.items()):
        cats = collections.Counter(f"{r[1]} {r[3]}" for r in rs)
        pages = sorted({r[0] for r in rs})
        print(f"   {loc} [{','.join(pages)}] {dict(cats)}\n      code: {code}\n      line: {src}")
