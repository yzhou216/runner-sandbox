# Usage: gapcheck.py STATES.json REPORTS
# For each state, the pages whose staff or system gaps lie below the
# natural ones of the spacing that the state sets, in staff spaces.
import sys, os, csv, json, collections
states = json.load(open(sys.argv[1]))
rep = sys.argv[2]
TOL = 0.01  # staff spaces


def natural(st):
    p, v = st["piece"], st["state"]
    name = v[2:] if v.startswith("v-") else ""
    staff, system = 5.0, 8.0
    if p.endswith("op129"):
        staff, system = 8.0, 11.0
        if ("-ssd" in name or name.endswith("-paper")):
            system = 8.0
        if name.endswith("-min"):
            staff = 5.0
        if name.endswith("-all"):
            staff, system = 5.0, 8.0
    for key, s, y in (("diabeli.op149.1", 16, 18), ("diabeli.op149.2", 16, 18), ("op149-3", 16, 18), ("op149-4", 14, 18),
                      ("op149-20", 12, 8), ("op149-23", 10, 8), ("op149-10", 12, 8), ("op149-14", 12, 8)):
        if p.endswith("/" + key):
            staff, system = s, y
            if "-sgd" in name:
                staff = 5.0
            if "-ssp" in name:
                system = 8.0
            # Layout commits that remove the basic-distance override
            if key in ("op149-10", "op149-14") and st["kind"] == "commit" and not st["sha"].startswith("508c"):
                staff = 5.0
    return staff, system


for st in states:
    d = os.path.join(rep, st["state"])
    status = open(os.path.join(d, "status.txt")).read().strip() if os.path.exists(os.path.join(d, "status.txt")) else "missing"
    gp = os.path.join(d, "gaps.tsv")
    if status != "ok" or not os.path.exists(gp):
        print(f"{st['state']}\t{status}")
        continue
    ns, ny = natural(st)
    bad = collections.defaultdict(list)
    for r in csv.DictReader(open(gp), delimiter="\t"):
        g = float(r["gap_ss"])
        nat = ns if r["kind"] == "staff" else ny
        if g < nat - TOL:
            bad[(r["key"], int(r["page"]))].append((r["kind"], g))
    npages = collections.Counter()
    for r in csv.DictReader(open(os.path.join(d, "pages.tsv")), delimiter="\t"):
        npages[r["key"]] += 1
    out = []
    for (k, pg), v in sorted(bad.items()):
        mins = {}
        for kind, g in v:
            mins[kind] = min(mins.get(kind, 99), g)
        out.append(f"{k}:{pg}(" + ",".join(f"{kk[0]}{vv:.2f}" for kk, vv in sorted(mins.items())) + ")")
    print(f"{st['state']}\tok\tnat {ns:g}/{ny:g}\tpages {dict(npages)}\tcompressed {len(out)}: " + " ".join(out))
