# Usage: cmp2.py REPORTS HEAD VARIANT HEADCLS.tsv
# Real contacts of HEAD that the VARIANT lacks, and those the VARIANT adds,
# matched by paper size, file, classes and source locations (page ignored).
# Tuplet digits of HEAD count only where HEADCLS marks them outer; the
# variant's tuplet digits are listed apart, since they are not classified.
import csv, sys, os, collections, re
rep, A, B, clsf = sys.argv[1:5]
def real(r):
    if not (float(r["area"]) > 0 or float(r["dist"]) <= 0): return False
    pair = {r["clsA"], r["clsB"]}
    if pair == {"brtip", "stem"}: return False
    if "diag" in pair and ("R" in r["tokA"][:2] or "R" in r["tokB"][:2]): return False
    if r["clsA"] == "diag" and r["clsB"] == "ledger" and "tuplet" in r["tokA"]: return False
    if "diag" in pair and "fing" in pair: return False
    return True
bn = lambda s: re.sub(r"^.*/", "", s)
def key(r):
    size = "a4" if "-a4-" in r["key"] else "let"; f = r["key"].split("/")[-1]
    a = (r["clsA"] + "/" + r["nameA"], bn(r["srcA"])); b = (r["clsB"] + "/" + r["nameB"], bn(r["srcB"]))
    if r["clsA"] in ("staff", "ledger", "bar"): a = (r["clsA"], "")
    if r["clsB"] in ("staff", "ledger", "bar"): b = (r["clsB"], "")
    return (size, f) + tuple(sorted([a, b]))
def load(s): return [r for r in csv.DictReader(open(os.path.join(rep, s, "contacts.tsv")), delimiter="\t") if real(r)]
outer = collections.Counter(); inside = collections.Counter()
for r in csv.DictReader(open(clsf), delimiter="\t"):
    if r["cat"].startswith("staff x tuplet"):
        (outer if r["where"] == "outer" else inside)[(r["size"], r["file"], r["page"], r["bboxB"])] += 1
a = load(A); b = load(B)
def tup(r): return {r["clsA"], r["clsB"]} == {"staff", "text"}
def keep_head(r):
    if not tup(r): return True
    size = "a4" if "-a4-" in r["key"] else "let"; bb = r["bboxB"] if r["clsA"] == "staff" else r["bboxA"]
    return outer[(size, r["key"].split("/")[-1], r["page"], bb)] > 0
ca = collections.Counter(key(r) for r in a if keep_head(r)); cb = collections.Counter(map(key, b))
ca_all = collections.Counter(map(key, a))
gone = ca - cb; added = cb - ca_all
print(f"{A} vs {B}: head contacts gone {sum(gone.values())}, added {sum(added.values())}")
for lab, c in (("gone", gone), ("added", added)):
    for k, n in sorted(c.items()):
        print(f"  {lab} {n} {k[0]} {k[1]} {k[2][0]} {k[2][1]} x {k[3][0]} {k[3][1]}")
