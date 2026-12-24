# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: srcdiff.py A_DIR B_DIR [map]
# Contacts of A and B matched by file key, kind, and the sources of both
# objects (file:line, column dropped); prints those only in A and only in B.
import sys, csv, collections, re
def rows(d):
    return list(csv.DictReader(open(d + "/contacts.tsv"), delimiter="\t"))
def k(r, mp):
    key = r["key"]
    for a, b in mp:
        key = key.replace(a, b)
    s = lambda x: re.sub(r":\d+$", "", x)
    return (key, r["clsA"], r["nameA"], r["clsB"], r["nameB"], s(r["srcA"]), s(r["srcB"]))
mp = [tuple(x.split("=")) for x in sys.argv[3:]]
A, B = rows(sys.argv[1]), rows(sys.argv[2])
ca = collections.Counter(k(r, mp) for r in A)
cb = collections.Counter(k(r, mp) for r in B)
pa = collections.defaultdict(list)
for r in A: pa[k(r, mp)].append(r["page"])
pb = collections.defaultdict(list)
for r in B: pb[k(r, mp)].append(r["page"])
print(f"A {len(A)} B {len(B)}")
for x in sorted(set(ca) | set(cb)):
    if ca[x] != cb[x]:
        print(f"{ca[x]}->{cb[x]}", *x, "pagesA", ",".join(pa[x]), "pagesB", ",".join(pb[x]), sep="\t")
