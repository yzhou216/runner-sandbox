# Usage: classify.py REPORTDIR PIECEDIR OUT.tsv
# Writes the real contacts of a state with a category; tuplet digits on
# staff lines are marked inside (normal) or outer.
import csv, sys, os, io, zipfile, collections, re
import pymupdf
rep, piecedir, out = sys.argv[1:4]
def real(r):
    if not (float(r["area"]) > 0 or float(r["dist"]) <= 0): return False
    pair = {r["clsA"], r["clsB"]}
    if pair == {"brtip", "stem"}: return False
    if "diag" in pair and ("R" in r["tokA"][:2] or "R" in r["tokB"][:2]): return False
    if r["clsA"] == "diag" and r["clsB"] == "ledger" and "tuplet" in r["tokA"]: return False
    return True
docs = {}
def doc(key):
    if key not in docs:
        z, m = key.split("/", 1)
        docs[key] = pymupdf.open(stream=zipfile.ZipFile(os.path.join(piecedir, z)).read(m), filetype="pdf")
    return docs[key]
lines_cache = {}
def staff_lines(key, pno):
    k = (key, pno)
    if k not in lines_cache:
        page = doc(key)[pno - 1]; ys = collections.defaultdict(list)
        for d in page.get_drawings():
            for it in d["items"]:
                if it[0] == "l":
                    p, q = it[1], it[2]
                    if abs(p.y - q.y) < 0.01 and abs(q.x - p.x) > 40: ys[round(p.y, 1)].append((min(p.x, q.x), max(p.x, q.x)))
                elif it[0] == "re":
                    r = it[1]
                    if r.height < 1.0 and r.width > 40: ys[round((r.y0 + r.y1) / 2, 1)].append((r.x0, r.x1))
        lines_cache[k] = ys
    return lines_cache[k]
def staff_of(key, pno, liney, x):
    ys = sorted(y for y, xs in staff_lines(key, pno).items() if any(a - 1 <= x <= b + 1 for a, b in xs))
    # find run of 5 equally spaced lines containing liney
    for i in range(len(ys) - 4):
        five = ys[i:i + 5]; st = [b - a for a, b in zip(five, five[1:])]
        if max(st) - min(st) < 0.3 and max(st) < 12 and any(abs(y - liney) < 0.6 for y in five):
            return five[0], five[4]
    return None
def cat(r):
    a, b = r["nameA"], r["nameB"]; ca, cb = r["clsA"], r["clsB"]
    def nm(c, n, t):
        if c == "curve": return "tie" if t.lstrip("_").startswith("~") else "slur"
        if c == "acc": return n.split(".")[-1]
        if c == "text" and n in ("three", "six", "five"): return "tuplet number"
        return n.split(".")[-1] if c in ("flag", "script") else c
    return f"{nm(ca,a,r['tokA'])} x {nm(cb,b,r['tokB'])}"
rows = [r for r in csv.DictReader(open(os.path.join(rep, "contacts.tsv")), delimiter="\t") if real(r)]
w = csv.writer(open(out, "w"), delimiter="\t")
w.writerow(["size", "file", "page", "cat", "where", "srcA", "srcB", "area", "dist", "bboxA", "bboxB"])
for r in rows:
    c = cat(r); where = ""
    if {r["clsA"], r["clsB"]} == {"staff", "text"}:
        sa, sb = (r["bboxA"], r["bboxB"]) if r["clsA"] == "staff" else (r["bboxB"], r["bboxA"])
        l = list(map(float, sa.split(","))); t = list(map(float, sb.split(",")))
        st = staff_of(r["key"], int(r["page"]), (l[1] + l[3]) / 2, (t[0] + t[2]) / 2)
        cy = (t[1] + t[3]) / 2
        where = "nostaff" if st is None else ("inside" if st[0] - 0.3 <= cy <= st[1] + 0.3 else "outer")
    size = "a4" if "-a4-" in r["key"] else "let"
    w.writerow([size, r["key"].split("/")[-1], r["page"], c, where, re.sub(r"^.*/", "", r["srcA"]), re.sub(r"^.*/", "", r["srcB"]), r["area"], r["dist"], r["bboxA"], r["bboxB"]])
