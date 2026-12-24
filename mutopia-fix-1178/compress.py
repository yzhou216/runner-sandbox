# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: compress.py REPORT SRCDIR
#
# Prints the compressed pages of one engraved state: pages with a staff or
# system gap (gaps.tsv of measure.py, in staff spaces) more than 0.02 pt
# below the natural gap that the spacing settings of the sources in SRCDIR
# imply (natural.py).  Gaps across a title are not in gaps.tsv.
import sys
import os
import csv
import collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import natural as nat

TOL_PT = 0.02


def compressed(report, srcdir):
    n = nat.natural(srcdir)
    bad = collections.defaultdict(dict)
    pages = collections.Counter()
    p = os.path.join(report, "pages.tsv")
    if os.path.exists(p):
        for r in csv.DictReader(open(p), delimiter="\t"):
            pages[r["key"]] += 1
    g = os.path.join(report, "gaps.tsv")
    if not os.path.exists(g):
        return n, pages, {}
    for r in csv.DictReader(open(g), delimiter="\t"):
        gap, ss = float(r["gap_ss"]), float(r["ss"])
        want = n["staff"] if r["kind"] == "staff" else n["system"]
        if gap < want - TOL_PT / ss:
            k = (r["key"], int(r["page"]))
            bad[k][r["kind"]] = min(bad[k].get(r["kind"], 99.0), gap * ss)
    return n, pages, dict(bad)


def paper(key):
    k = key.lower()
    return "letter" if ("let" in k and "a4" not in k) else "a4"


if __name__ == "__main__":
    n, pages, bad = compressed(sys.argv[1], sys.argv[2])
    print(f"natural staff {n['staff']:g} system {n['system']:g} ss; {len(bad)} compressed pages")
    for (k, pg), v in sorted(bad.items()):
        print(f"  {paper(k)}\t{k}\t{pg}/{pages[k]}\t" + ", ".join(f"{kk} {vv:.2f} pt" for kk, vv in sorted(v.items())))
