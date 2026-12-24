import sys, csv, os, collections
g = {"__name__": "x", "sys": sys}
src = open(os.path.join(os.path.dirname(sys.argv[0]), "triage.py")).read()
exec(src.split("\ntot = collections")[0].replace("S = json.load(open(sys.argv[1]))", "").replace("rep = sys.argv[2]", "").replace("only = set(sys.argv[3:])", ""), g)
normal = g["normal"]
d = sys.argv[1]
L = collections.defaultdict(list)
for r in csv.DictReader(open(os.path.join(d, "links.tsv")), delimiter="\t"):
    L[(r["key"], r["page"])].append((float(r["x0"]), float(r["y0"]), float(r["x1"]), float(r["y1"]), r["uri"].split("/ly/", 1)[-1]))
def near(k, p, box):
    x0, y0, x1, y1 = box
    out = []
    for a in L[(k, p)]:
        if a[0] <= x1 + 0.5 and a[2] >= x0 - 0.5 and a[1] <= y1 + 0.5 and a[3] >= y0 - 0.5:
            out.append(a[4].split("/", 1)[-1].rsplit(":", 2)[0])
    return sorted(set(out))
for r in csv.DictReader(open(os.path.join(d, "contacts.tsv")), delimiter="\t"):
    if normal(r) or "a4" not in r["key"].lower() and "let" in r["key"].lower():
        continue
    A = [float(v) for v in r["bboxA"].split(",")]; B = [float(v) for v in r["bboxB"].split(",")]
    print(r["key"], r["page"], r["clsA"], r["nameA"][:18], r["clsB"], r["nameB"][:18], r["area"], "|", ",".join(near(r["key"], r["page"], A)), "|", ",".join(near(r["key"], r["page"], B)))
