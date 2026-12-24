import sys, csv, glob, os, collections, re
src = open(os.path.join(os.path.dirname(sys.argv[0]), "triage.py")).read()
src = src[:src.index("\n", src.index("return None", src.index("def normal")))] if "return None" in src else src
g = {"__name__": "x", "sys": sys}
exec(src.split("\nfor st in S")[0].replace("S = json.load(open(sys.argv[1]))", "").replace("rep = sys.argv[2]", "").replace("only = set(sys.argv[3:])", ""), g)
normal = g["normal"]
rep = sys.argv[1]
def load(st):
    c = collections.Counter(); rows = []
    for r in csv.DictReader(open(os.path.join(rep, st, "contacts.tsv")), delimiter="\t"):
        if normal(r): continue
        k = "x".join(sorted((r["clsA"], r["clsB"])))
        c[k] += 1; rows.append(r)
    return c, rows
for v in sorted(glob.glob(os.path.join(rep, "v-*-nofo"))):
    v = os.path.basename(v); p = v[2:-5]
    h = [os.path.basename(x) for x in glob.glob(os.path.join(rep, f"h-{p}-*"))]
    if not h: print(v, "no head"); continue
    ch, _ = load(h[-1]); cv, rv = load(v)
    fh = {k: n for k, n in ch.items() if "fing" in k}; fv = {k: n for k, n in cv.items() if "fing" in k}
    print(f"{p}: head fing {fh} | nofo fing {fv} | total {sum(ch.values())} -> {sum(cv.values())}")
