# usage: cmp.py HEADREPORT VARREPORT [file-filter]
# Compares contacts (area > 0 or dist == 0) by paper, kind pair, and near,
# over-full systems (staff right end past the margin), ink outside the page,
# and the warnings of the log
import sys, csv, collections, re
h, v = sys.argv[1], sys.argv[2]
flt = sys.argv[3] if len(sys.argv) > 3 else ""
patch = sys.argv[4] if len(sys.argv) > 4 else None
# Line map old -> new per file, from the variant's patch
lmap = {}
if patch:
    cur = None
    for l in open(patch):
        if l.startswith("+++ "):
            cur = re.sub(r".*/(?:clementi-op42-)?", "", l.strip())
            lmap[cur] = []
        elif l.startswith("@@"):
            m = re.match(r"@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))?", l)
            o, oc, n, nc = int(m[1]), int(m[2] or 1), int(m[3]), int(m[4] or 1)
            lmap[cur].append((o, oc, n, nc))


def remap(near):
    f, _, rest = near.partition(":")
    if f not in lmap or not rest:
        return near
    ln, _, col = rest.partition(":")
    ln = int(ln)
    shift = 0
    for o, oc, n, nc in lmap[f]:
        if ln >= o + oc:
            shift += nc - oc
    return f"{f}:{ln + shift}:{col}"


def contacts(d, head=False):
    c = collections.Counter()
    for r in csv.DictReader(open(d + "/classified.tsv"), delimiter="\t"):
        if float(r["area"]) > 0 or float(r["dist"]) == 0:
            near = r["near"].split("ilys/")[-1].replace("clementi-op42-", "")
            if head:
                near = remap(near)
            c[("A4" if "a4" in r["key"] else "LT", r["kindA"] + "/" + r["kindB"], near)] += 1
    return c


def overfull(d):
    s = set()
    for r in csv.DictReader(open(d + "/systems.tsv"), delimiter="\t"):
        w = 595.28 if "a4" in r["key"] else 612.0
        if float(r["x1"]) > w - 42.0:
            s.add(("A4" if "a4" in r["key"] else "LT", r["page"], round(float(r["x1"]) - (w - 42.52), 1)))
    return s


def outside(d):
    return sorted((("A4" if "a4" in r["key"] else "LT"), r["page"], r["ink_x0"], r["ink_x1"])
                  for r in csv.DictReader(open(d + "/pages.tsv"), delimiter="\t") if r["outside"] == "1")


def warns(d):
    c = collections.Counter()
    for l in open(d + "/piece.log", errors="replace"):
        if re.search(r"warning|WARNING|error", l):
            c[re.sub(r".*/ilys/", "", l.strip())] += 1
    return c


def pages(d):
    return collections.Counter(r["key"][-7:-4] for r in csv.DictReader(open(d + "/pages.tsv"), delimiter="\t"))


print("status", open(v + "/status.txt").read().strip(), "pages", dict(pages(h)), "->", dict(pages(v)))
ch, cv = contacts(h, True), contacts(v)
tot = lambda c: (sum(n for k, n in c.items() if k[0] == "A4"), sum(n for k, n in c.items() if k[0] == "LT"))
print("contacts A4/LT", tot(ch), "->", tot(cv))
for k in sorted(set(ch) | set(cv)):
    if ch[k] != cv[k] and flt in k[2]:
        print(f"  {k[0]} {k[1]:22s} {k[2]:40s} {ch[k]} -> {cv[k]}")
oh, ov = overfull(h), overfull(v)
print("overfull gone", sorted(oh - ov), "new", sorted(ov - oh))
print("outside", outside(h), "->", outside(v)) if outside(h) != outside(v) else None
wh, wv = warns(h), warns(v)
for k in sorted(set(wh) | set(wv)):
    if wh[k] != wv[k]:
        print(f"  warn {wh[k]} -> {wv[k]}: {k[:150]}")
