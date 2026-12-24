# Usage: triage.py STATES.json REPORTS [STATE...]
# Head contacts less those the method treats as normal or that are
# artifacts of the classification, by piece and class.
import sys, csv, json, collections
S = json.load(open(sys.argv[1]))
rep = sys.argv[2]
only = set(sys.argv[3:])
DIG = {"zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"}


def bb(s):
    return [float(v) for v in s.split(",")]


def normal(r):
    a, b = r["clsA"], r["clsB"]
    pair = {a, b}
    cx = (float(r["x0"]) + float(r["x1"])) / 2
    A, B = bb(r["bboxA"]), bb(r["bboxB"])
    if pair == {"brtip", "stem"}:
        return "bracket"
    if pair in ({"fing", "ledger"}, {"fing", "staff"}):
        return "digit-line"
    if pair == {"staff", "text"} and (r["nameA"] in DIG or r["nameB"] in DIG):
        return "digit-line"
    if "diag" in pair and pair & {"staff", "stem"}:
        d = A if a == "diag" else B
        if d[2] - d[0] > 8 and d[3] - d[1] < 4:
            return "mmrest"
    if "curve" in pair and pair & {"flag", "head", "stem"}:
        c = A if a == "curve" else B
        if min(abs(cx - c[0]), abs(cx - c[2])) < 3.0:
            return "curve-end"
    return None


tot = collections.Counter()
for s in S:
    if not s.get("head") or (only and s["state"] not in only):
        continue
    rows = list(csv.DictReader(open(f"{rep}/{s['state']}/contacts.tsv"), delimiter="\t"))
    real = collections.Counter()
    for r in rows:
        if normal(r):
            continue
        k = f"{r['clsA']}x{r['clsB']}"
        if k in ("barxtext", "barxdyn"):
            k += "(" + ("a4" if "a4" in r["key"] else "let") + ")"
        real[k] += 1
    tot.update({k.split("(")[0]: v for k, v in real.items()})
    print(f"{s['piece']}\t{sum(real.values())}\t" + ", ".join(f"{k} {v}" for k, v in sorted(real.items())))
print("TOTAL", sum(tot.values()), sorted(tot.items(), key=lambda x: -x[1]))
