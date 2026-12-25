# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: analyze.py REPORT [PARENT_REPORT]
#
# Summarizes the report of measure2.py for one state: warnings, compressed
# pages of each output file (facing outer staff lines of two staves of one
# system less than 5 staff spaces apart, or of two systems less than 8,
# by more than 0.02 staff spaces, in the staff space of either staff),
# systems whose staves or ink end right of the common right end of the
# staves of the file, ink past the paper, and the contacts and near misses.
# With PARENT_REPORT, also the contacts that differ, matched by the
# classes of the two objects and the source of the nearest note head.
import sys
import os
import re
import csv
import collections


def rows(d, name):
    p = os.path.join(d, name)
    if not os.path.exists(p):
        return []
    with open(p) as f:
        return list(csv.DictReader(f, delimiter="\t"))


def warnings(d):
    p = os.path.join(d, "piece.log")
    if not os.path.exists(p):
        return ["(no log)"]
    out = []
    for line in open(p, errors="replace"):
        if re.search(r"warning|error|programming|compress|not smart|failed", line, re.I):
            out.append(re.sub(r"^.*?/ftp/", "", line.strip()))
    return out


def compressed(d):
    out = collections.defaultdict(dict)
    for r in rows(d, "gaps.tsv"):
        lim = 5 if r["kind"] == "staff" else 8
        gu, gl = float(r["gap_ss_upper"]), float(r["gap_ss_lower"])
        g = min(gu, gl)
        if g < lim - 0.02:
            k = (r["key"], int(r["page"]))
            prev = out[r["key"]].get(int(r["page"]))
            short = lim - g
            if prev is None or short > prev[0]:
                out[r["key"]][int(r["page"])] = (short, r["kind"], gu, gl, r["system"], r["index"])
    return out


def overruns(d):
    st = rows(d, "staves.tsv")
    byfile = collections.defaultdict(list)
    for r in st:
        byfile[r["key"]].append(r)
    out = []
    for key, rs in byfile.items():
        ends = collections.Counter(round(float(r["x1"]), 1) for r in rs)
        mode = ends.most_common(1)[0][0]
        seen = set()
        for r in rs:
            k = (r["page"], r["system"])
            if k in seen:
                continue
            seen.add(k)
            x1 = max(float(q["x1"]) for q in rs if (q["page"], q["system"]) == k)
            ink = float(r["sys_ink_x1"] or 0)
            if x1 > mode + 0.05 or ink > x1 + 0.26:
                out.append((key, int(r["page"]), int(r["system"]), mode, x1 - mode, ink - x1, ink - mode,
                            r["ink_cls"], r["ink_name"], r["ink_src"]))
    return out


def ckey(r):
    return (r["key"], r["clsA"], r["nameA"], r["clsB"], r["nameB"], r["head_src"])


def summary(d):
    print(f"== {d}")
    for n in ("status.txt",):
        p = os.path.join(d, n)
        print("status:", open(p).read().strip() if os.path.exists(p) else "missing")
    w = warnings(d)
    print(f"warning lines: {len(w)}")
    for line, c in collections.Counter(re.sub(r":\d+:\d+:", ":L:C:", x) for x in w).most_common():
        print(f"  {c} x {line[:200]}")
    pages = rows(d, "pages.tsv")
    np_ = collections.Counter(r["key"] for r in pages)
    print("pages:", ", ".join(f"{k} {v}" for k, v in sorted(np_.items())))
    out = [r for r in pages if r["outside"] == "1"]
    for r in out:
        print(f"  ink past paper: {r['key']} p{r['page']} ink {r['ink_x0']},{r['ink_y0']},{r['ink_x1']},{r['ink_y1']} "
              f"of {r['width']}x{r['height']}: {r['out_cls']}")
    cp = compressed(d)
    print("compressed pages:")
    for key in sorted(np_):
        pg = cp.get(key, {})
        print(f"  {key}: {len(pg)}" + ("" if not pg else " (" + ", ".join(
            f"p{p} {v[1]} short {v[0]:.2f}" for p, v in sorted(pg.items())) + ")"))
    print("systems past the right end of the staves of the file, or ink right of their staves:")
    for o in overruns(d):
        print(f"  {o[0]} p{o[1]} s{o[2]}: staves end {o[4]:+.3f} from {o[3]}, ink {o[5]:+.3f} past staves, "
              f"{o[6]:+.3f} past common end: {o[7]} {o[8]} {o[9]}")
    cs = rows(d, "contacts.tsv")
    print(f"contacts: {len(cs)}")
    kinds = collections.Counter((r["key"], f"{r['clsA']}x{r['clsB']}") for r in cs)
    for (k, kk), v in sorted(kinds.items()):
        print(f"  {k} {kk}: {v}")
    near = rows(d, "near.tsv")
    print(f"near misses (0 < d < 0.05 pt): {len(near)}; below 0.01: "
          f"{sum(1 for r in near if float(r['dist']) < 0.01)}")
    return cs


def main():
    d = sys.argv[1]
    cs = summary(d)
    if len(sys.argv) > 2:
        p = sys.argv[2]
        pc = rows(p, "contacts.tsv")
        a = collections.Counter(ckey(r) for r in pc)
        b = collections.Counter(ckey(r) for r in cs)
        print(f"contacts vs {p}: {sum(a.values())} -> {sum(b.values())}")
        for k, v in sorted((a - b).items()):
            print(f"  only parent {v}: {k}")
        for k, v in sorted((b - a).items()):
            print(f"  only state {v}: {k}")


if __name__ == "__main__":
    main()
