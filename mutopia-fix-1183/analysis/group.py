# Group the kept contacts of the heads by piece, kind, and source line.
import sys, csv, os, re, collections
an = sys.argv[1]
heads = sys.argv[2:]
KIND = {
 "x:accxcurve": None, "x:curve": None, "x:curvexledger": None, "x:curvexflag": None, "x:curvexstem": None,
}
def token_has_tie(tree, src):
    p = src.split(":")
    if len(p) < 3: return False
    f = os.path.join(tree, p[0])
    if not os.path.exists(f): return False
    lines = open(f, encoding="utf-8", errors="replace").read().splitlines()
    line, col = int(p[1]), int(p[2])
    if line - 1 >= len(lines): return False
    s = lines[line - 1]; rest = s[col:]
    m = re.match(r"[^\s|]*", rest); tok = m.group(0) if m else ""
    return "~" in tok or s[:col].rstrip().endswith("~") or rest[len(tok):].lstrip().startswith("~")
NAMES = {"scripts.ustaccatissimo": "staccatissimo", "scripts.dstaccatissimo": "staccatissimo",
         "accidentals.natural": "natural", "accidentals.sharp": "sharp", "accidentals.flat": "flat",
         "flags.d4": "flag", "flags.u3": "flag", "flags.d3": "flag", "flags.u4": "flag",
         "scripts.trill": "trill", "rests.0": "whole rest", "rests.2": "quarter rest", "noteheads.s2": "note head"}
def label(r, tree):
    cat = r["cat"]
    if cat == "tuplet-on-staff": return "tuplet number on staff line"
    if cat == "text-on-staff": return "text on staff line"
    a, b = r["clsA"], r["clsB"]
    def nm(cls, name, src):
        if cls == "curve":
            return "tie" if token_has_tie(tree, src) else "slur"
        if cls in ("staff", "ledger", "bar", "stem", "beam"):
            return {"staff": "staff line", "ledger": "ledger line", "bar": "bar line"}.get(cls, cls)
        if cls == "dyn": return "dynamic " + name
        if cls == "text": return "text"
        if name.startswith("flags."): return "flag"
        if name.startswith("noteheads."): return "note head"
        return NAMES.get(name, name)
    x = nm(a, r["nameA"], r["srcA"]); y = nm(b, r["nameB"], r["srcB"])
    return f"{x} on {y}"
out = []
for h in heads:
    st, piece = h.split("=")
    tree = os.path.join(an, "trees", st, "ftp", piece)
    rows = list(csv.DictReader(open(os.path.join(an, "kept", st + ".tsv")), delimiter="\t"))
    rows = [r for r in rows if r["cat"] != "x:diagxledger"]
    g = collections.defaultdict(lambda: collections.defaultdict(list))
    for r in rows:
        good = lambda x: x not in ("", "-") and not x.startswith("/")
        src = r["srcA"] if good(r["srcA"]) else (r["srcB"] if good(r["srcB"]) else "")
        src = re.sub(r"^[^/]*-lys/(parts/\.\./)?", "", ":".join(src.split(":")[:2]))
        paper = "A4" if "-a4-" in r["key"] else "letter"
        f = r["key"].split("/", 1)[1].removesuffix(".pdf")
        name0 = piece.split("/")[-1]
        f = "score" if f == name0 else f.removeprefix(name0 + "-").replace("concerto-", "c")
        g[(label(r, tree), src)][paper].append(f"{f} {r['page']}")
    name = piece.split("/")[-1]
    out.append(f"\n**{name}**, {len(rows)} contacts\n")
    bykind = collections.defaultdict(list)
    for (k, src), pp in g.items():
        bykind[k].append((src, pp))
    for k in sorted(bykind, key=lambda k: -sum(len(v) for s, pp in bykind[k] for v in pp.values())):
        items = []
        def keyf(x):
            m = re.match(r"(.*):(\d+)$", x[0]); return (m.group(1), int(m.group(2))) if m else (x[0], 0)
        for src, pp in sorted(bykind[k], key=keyf):
            a = collections.Counter(pp.get("A4", [])); l = collections.Counter(pp.get("letter", []))
            fmt = lambda c: ", ".join((f"{p}" if n == 1 else f"{p} ({n})") for p, n in sorted(c.items()))
            if a == l:
                items.append(f"{src if src not in ("-", "") else "no source"}: both {fmt(a)}")
            else:
                items.append(f"{src if src not in ("-", "") else "no source"}: A4 {fmt(a) or 'none'}; L {fmt(l) or 'none'}")
        n = sum(len(v) for s, pp in bykind[k] for v in pp.values())
        out.append(f"- {k}, {n}: " + "; ".join(f"{i.split(': ',1)[0]} {i.split(': ',1)[1]}" for i in items))
print("\n".join(out))
